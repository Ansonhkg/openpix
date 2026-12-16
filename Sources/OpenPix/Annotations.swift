import AppKit

extension Overlay {
  enum Target: Equatable {
    case xGuide(Int)
    case yGuide(Int)
    case distance(Int)
    case pin(Int)
    case box(Int)
    case selection
  }

  struct Segment {
    let target: Target
    let a, b: CGPoint
    var vertical: Bool { a.x == b.x }
    var coordinate: CGFloat { vertical ? a.x : a.y }
    var span: ClosedRange<CGFloat> {
      let lo = vertical ? a.y : a.x
      let hi = vertical ? b.y : b.x
      return min(lo, hi)...max(lo, hi)
    }
    func closest(to p: CGPoint) -> CGPoint {
      let v = min(span.upperBound, max(span.lowerBound, vertical ? p.y : p.x))
      return vertical ? CGPoint(x: coordinate, y: v) : CGPoint(x: v, y: coordinate)
    }
  }

  // Use the same finite segments for hit testing, dragging and distance limits.
  var segments: [Segment] {
    var lines = [Segment]()
    func h(_ t: Target, _ y: CGFloat, _ r: CGRect) {
      lines.append(Segment(target: t, a: CGPoint(x: r.minX, y: y), b: CGPoint(x: r.maxX, y: y)))
    }
    func v(_ t: Target, _ x: CGFloat, _ r: CGRect) {
      lines.append(Segment(target: t, a: CGPoint(x: x, y: r.minY), b: CGPoint(x: x, y: r.maxY)))
    }
    func rectangle(_ t: Target, _ r: CGRect) {
      h(t, r.minY, r)
      h(t, r.maxY, r)
      v(t, r.minX, r)
      v(t, r.maxX, r)
    }
    for (i, x) in xs.enumerated() { v(.xGuide(i), x, bounds) }
    for (i, y) in ys.enumerated() { h(.yGuide(i), y, bounds) }
    for (i, p) in pins.enumerated() {
      h(.pin(i), p.point.y, p.bounds)
      v(.pin(i), p.point.x, p.bounds)
    }
    for (i, line) in held.enumerated() {
      lines.append(Segment(target: .distance(i), a: line.0, b: line.1))
    }
    for (i, r) in boxes.enumerated() { rectangle(.box(i), r) }
    if let selection { rectangle(.selection, selection) }
    return lines
  }
  func limits() -> (xs: [CGFloat], ys: [CGFloat]) {
    guard controller?.stopAtLines != false else { return ([], []) }
    var xStops = [CGFloat]()
    var yStops = [CGFloat]()
    for s in segments {
      if s.vertical {
        if s.span.contains(cursor.y) { xStops.append(s.coordinate) }
      } else if s.span.contains(cursor.x) {
        yStops.append(s.coordinate)
      }
    }
    return (xStops, yStops)
  }

  var hit: Segment? {
    guard active, !background, !shooting, !exporting, anchor == nil else { return nil }
    var best: Segment?
    var distance: CGFloat = 5
    for s in segments {
      let p = s.closest(to: cursor)
      let d = hypot(p.x - cursor.x, p.y - cursor.y)
      if d <= distance {
        best = s
        distance = d
      }
    }
    return best
  }
  func drawHandle() {
    guard !shooting, !exporting, !background, let line = edit?.line ?? hit else { return }
    let p = line.closest(to: cursor)
    let length = min(26, max(10, line.span.upperBound - line.span.lowerBound))
    let size = line.vertical ? CGSize(width: 7, height: length) : CGSize(width: length, height: 7)
    let center = CGPoint(
      x: max(size.width / 2, min(bounds.width - size.width / 2, p.x)),
      y: max(size.height / 2, min(bounds.height - size.height / 2, p.y)))
    let rect = CGRect(
      x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width,
      height: size.height)
    let pill = NSBezierPath(roundedRect: rect, xRadius: 3.5, yRadius: 3.5)
    NSColor.black.withAlphaComponent(0.4).setStroke()
    pill.lineWidth = 2
    pill.stroke()
    NSColor.white.setFill()
    pill.fill()
  }

  // Each arm of a pinned crosshair can become an independent distance.
  func detach(_ s: Segment) -> Segment {
    guard case .pin(let i) = s.target else { return s }
    let p = pins.remove(at: i)
    let r = p.bounds
    if s.vertical {
      held.append((CGPoint(x: r.minX, y: p.point.y), CGPoint(x: r.maxX, y: p.point.y)))
    } else {
      held.append((CGPoint(x: p.point.x, y: r.minY), CGPoint(x: p.point.x, y: r.maxY)))
    }
    let t = Target.distance(held.count)
    held.append((s.a, s.b))
    return Segment(target: t, a: s.a, b: s.b)
  }
  func removeLine(_ line: Segment) {
    switch detach(line).target {
    case .xGuide(let i): xs.remove(at: i)
    case .yGuide(let i): ys.remove(at: i)
    case .distance(let i): held.remove(at: i)
    case .box(let i): boxes.remove(at: i)
    case .selection:
      selection = nil
      snapDrag = nil
      stopAnimation()
    case .pin: break
    }
    needsDisplay = true
  }
  struct Edit {
    var line: Segment
    var point: CGPoint
    let right: Bool
  }
  func moveLine() {
    guard var e = edit else { return }
    let dx = cursor.x - e.point.x
    let dy = cursor.y - e.point.y
    if e.right {
      // A right-drag still draws a free rectangle.
      guard hypot(dx, dy) >= 3 else { return }
      edit = nil
      anchor = e.point
      selection = nil
      snapDrag = nil
      free = true
      updateSelection()
      return
    }
    guard dx != 0 || dy != 0 else { return }
    let line = detach(e.line)
    let rect: CGRect
    switch line.target {
    case .selection:
      guard let selection else { return }
      rect = selection
    case .box(let i): rect = boxes[i]
    default:
      rect = CGRect(
        x: min(line.a.x, line.b.x), y: min(line.a.y, line.b.y),
        width: abs(line.b.x - line.a.x), height: abs(line.b.y - line.a.y))
    }
    let x = max(-rect.minX, min(bounds.width - rect.maxX, dx))
    let y = max(-rect.minY, min(bounds.height - rect.maxY, dy))
    func moved(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + x, y: p.y + y) }
    let a = moved(line.a)
    let b = moved(line.b)
    switch line.target {
    case .xGuide(let i): xs[i] = a.x
    case .yGuide(let i): ys[i] = a.y
    case .distance(let i): held[i] = (a, b)
    case .box(let i): boxes[i] = rect.offsetBy(dx: x, dy: y)
    case .selection:
      selection = rect.offsetBy(dx: x, dy: y)
      if let drag = snapDrag {
        snapDrag = SnapDrag(start: moved(drag.start), end: moved(drag.end), square: drag.square)
      }
    case .pin: break
    }
    e.line = Segment(target: line.target, a: a, b: b)
    e.point = cursor
    edit = e
    needsDisplay = true
  }

  // The model always has the final size. Only the outline interpolates.
  func stopAnimation() {
    snapTimer?.invalidate()
    snapTimer = nil
    animatedRect = nil
  }
  func animateSnap(from start: CGRect?) {
    stopAnimation()
    guard let start, let end = selection, start != end,
      !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    else { return }
    animatedRect = start
    let began = ProcessInfo.processInfo.systemUptime
    let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] timer in
      guard let self else {
        timer.invalidate()
        return
      }
      MainActor.assumeIsolated {
        let t = min(1, (ProcessInfo.processInfo.systemUptime - began) / 0.16)
        let k = 1 - pow(1 - t, 3)
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * k }
        self.animatedRect = CGRect(
          x: mix(start.minX, end.minX), y: mix(start.minY, end.minY),
          width: mix(start.width, end.width), height: mix(start.height, end.height))
        if t >= 1 { self.stopAnimation() }
        self.needsDisplay = true
      }
    }
    snapTimer = timer
    RunLoop.main.add(timer, forMode: .common)
  }
}
