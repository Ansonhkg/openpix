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
  func rectangle(for target: Target) -> CGRect? {
    switch target {
    case .selection: return selection
    case .box(let i): return boxes.indices.contains(i) ? boxes[i] : nil
    default: return nil
    }
  }
  var rectangleAtCursor: Segment? {
    guard active, !background, !shooting, !exporting, anchor == nil else { return nil }
    let target: Target
    if selection?.contains(cursor) == true {
      target = .selection
    } else if let i = boxes.lastIndex(where: { $0.contains(cursor) }) {
      target = .box(i)
    } else {
      return nil
    }
    return segments.first { $0.target == target }
  }
  var handles: [Segment] {
    guard active, !shooting, !exporting, !background, anchor == nil,
      let line = edit?.line ?? hit ?? rectangleAtCursor
    else { return [] }
    guard rectangle(for: line.target) != nil else { return [line] }
    if line.target == animationTarget && animatedRect != nil { return [] }
    return segments.filter { $0.target == line.target }
  }
  func drawHandle() {
    for line in handles {
      let isEdge = rectangle(for: line.target) != nil
      let p =
        isEdge
        ? CGPoint(x: (line.a.x + line.b.x) / 2, y: (line.a.y + line.b.y) / 2)
        : line.closest(to: cursor)
      drawPill(line, at: p, edge: isEdge)
    }
  }
  private func drawPill(_ line: Segment, at p: CGPoint, edge: Bool) {
    let length = min(26, max(7, line.span.upperBound - line.span.lowerBound - (edge ? 12 : 0)))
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
  func showDeletionMenu(for line: Segment) {
    let menu = NSMenu()
    let item = menu.addItem(
      withTitle: "Delete", action: #selector(deleteAnnotation(_:)), keyEquivalent: "")
    item.target = self
    item.representedObject = line
    item.image = NSImage(systemSymbolName: "trash", accessibilityDescription: nil)
    switch line.target {
    case .pin, .distance:
      let convert = menu.addItem(
        withTitle: "Extend to Blue Guide", action: #selector(extendGuide(_:)), keyEquivalent: "")
      convert.target = self
      convert.representedObject = line
    default: break
    }
    #if DEBUG
      if inspectMenu?(menu) == true { return }
    #endif
    // The screen overlay normally sits above standard popup menus.
    let original = window?.level
    window?.level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue - 1)
    defer { if let original { window?.level = original } }
    menu.popUp(positioning: nil, at: cursor, in: self)
  }
  @objc private func extendGuide(_ sender: NSMenuItem) {
    guard let line = sender.representedObject as? Segment,
      segments.contains(where: { $0.target == line.target && $0.a == line.a && $0.b == line.b })
    else { return }
    removeLine(line)
    addGuide(vertical: line.vertical, point: line.a)
    needsDisplay = true
  }
  @objc private func deleteAnnotation(_ sender: NSMenuItem) {
    guard let line = sender.representedObject as? Segment,
      segments.contains(where: { $0.target == line.target && $0.a == line.a && $0.b == line.b })
    else { return }
    removeLine(line)
  }
  func removeLine(_ line: Segment) {
    switch detach(line).target {
    case .xGuide(let i): xs.remove(at: i)
    case .yGuide(let i): ys.remove(at: i)
    case .distance(let i): held.remove(at: i)
    case .box(let i):
      stopAnimation()
      savedBoxes.remove(at: i)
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
    let translate: Bool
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
      keepSelection()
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
    if !e.translate, rectangle(for: line.target) != nil {
      let minimum: CGFloat = 1
      var next = rect
      if line.vertical {
        if line.coordinate == rect.minX {
          next.origin.x = max(0, min(rect.maxX - minimum, rect.minX + dx))
          next.size.width = rect.maxX - next.minX
        } else {
          next.size.width = min(bounds.width - rect.minX, max(minimum, rect.width + dx))
        }
      } else if line.coordinate == rect.minY {
        next.origin.y = max(0, min(rect.maxY - minimum, rect.minY + dy))
        next.size.height = rect.maxY - next.minY
      } else {
        next.size.height = min(bounds.height - rect.minY, max(minimum, rect.height + dy))
      }
      func resized(_ drag: SnapDrag?) -> SnapDrag? {
        drag.map {
          SnapDrag(
            start: next.origin, end: CGPoint(x: next.maxX, y: next.maxY), square: false,
            level: $0.level)
        }
      }
      if case .box(let i) = line.target {
        savedBoxes[i] = SavedBox(rect: next, drag: resized(savedBoxes[i].drag))
      } else {
        selection = next
        snapDrag = resized(snapDrag)
      }
      let x = line.coordinate == rect.minX ? next.minX : next.maxX
      let y = line.coordinate == rect.minY ? next.minY : next.maxY
      if line.vertical {
        e.line = Segment(
          target: line.target, a: CGPoint(x: x, y: next.minY), b: CGPoint(x: x, y: next.maxY))
      } else {
        e.line = Segment(
          target: line.target, a: CGPoint(x: next.minX, y: y), b: CGPoint(x: next.maxX, y: y))
      }
      e.point = CGPoint(
        x: e.point.x + (line.vertical ? x - line.coordinate : 0),
        y: e.point.y + (line.vertical ? 0 : y - line.coordinate))
      edit = e
      needsDisplay = true
      return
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
    case .box(let i):
      let drag = savedBoxes[i].drag
      savedBoxes[i] = SavedBox(
        rect: rect.offsetBy(dx: x, dy: y),
        drag: drag.map {
          SnapDrag(start: moved($0.start), end: moved($0.end), square: $0.square, level: $0.level)
        })
    case .selection:
      selection = rect.offsetBy(dx: x, dy: y)
      if let drag = snapDrag {
        snapDrag = SnapDrag(
          start: moved(drag.start), end: moved(drag.end), square: drag.square, level: drag.level)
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
  func animateSnap(from start: CGRect?, target: Target = .selection) {
    stopAnimation()
    animationTarget = target
    guard let start, let end = rectangle(for: target), start != end,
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
