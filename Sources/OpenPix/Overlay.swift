import AppKit
import Carbon.HIToolbox

final class Panel: NSPanel {
  override var canBecomeKey: Bool { !ignoresMouseEvents }
}

final class Overlay: NSView {
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  let pixels: Pixels
  let source: NSImage
  weak var controller: Controller?
  var cursor = CGPoint.zero
  var xs = [CGFloat](), ys = [CGFloat]()
  var held = [(CGPoint, CGPoint)]()
  struct SavedBox {
    var rect: CGRect
    var drag: SnapDrag?
  }
  var savedBoxes = [SavedBox]()
  var boxes: [CGRect] { savedBoxes.map(\.rect) }
  var animationTarget: Target = .selection
  var guideMode: Bool { controller?.guideMode == true }
  static let guideBlue = NSColor(srgbRed: 0.06, green: 0.55, blue: 1, alpha: 1)
  struct Pin: Equatable {
    let point: CGPoint
    let bounds: CGRect
  }
  var pins = [Pin]()
  var edit: Edit?
  var animatedRect: CGRect?
  var snapTimer: Timer?
  private var pendingPin: Pin?
  func keepSelection() {
    if let selection, !selection.isEmpty {
      savedBoxes.append(SavedBox(rect: selection, drag: snapDrag))
    }
    selection = nil
    snapDrag = nil
    stopAnimation()
  }
  #if DEBUG
    var inspectMenu: ((NSMenu) -> Bool)?
  #endif
  struct SnapDrag {
    let start: CGPoint
    let end: CGPoint
    let square: Bool
    var level: Int
  }
  var snapDrag: SnapDrag?
  var hoveredBox: Target? {
    if let target = hit?.target, rectangle(for: target) != nil { return target }
    return rectangleAtCursor?.target
  }
  func cycleTolerance() {
    // Target a single rectangle without changing the default for new measurements.
    let target = hoveredBox ?? (snapDrag?.end == cursor && anchor == nil ? .selection : nil)
    guard let target, anchor == nil else {
      level = (level + 1) % Self.thresholds.count
      updateSelection()
      message("Tolerance \(level+1) of 4")
      return
    }
    let original: SnapDrag?
    if case .box(let i) = target { original = savedBoxes[i].drag } else { original = snapDrag }
    guard var drag = original else {
      message("Free selection • no snapping")
      return
    }
    let old =
      animationTarget == target ? animatedRect ?? rectangle(for: target) : rectangle(for: target)
    drag.level = (drag.level + 1) % Self.thresholds.count
    let rect = pixels.selection(
      drag.start, drag.end, threshold: Self.thresholds[drag.level],
      xs: xs, ys: ys, square: drag.square, snap: true)
    if case .box(let i) = target {
      savedBoxes[i] = SavedBox(rect: rect, drag: drag)
    } else {
      selection = rect
      snapDrag = drag
    }
    animateSnap(from: old, target: target)
    message("Rectangle tolerance \(drag.level+1) of 4")
  }
  // Freeze the visible reading without turning it into a permanent click pin.
  var frozenHover: Pin?
  var hover: Pin? {
    guard !guideMode, active, !background, !shooting, !exporting, edit == nil, hit == nil,
      anchor == nil || pendingPin != nil,
      rectangleAtCursor == nil
    else { return nil }
    let pin = pendingPin ?? Pin(point: cursor, bounds: distances())
    return pins.contains(pin) ? nil : pin
  }
  var anchor: CGPoint?, selection: CGRect?
  var shift = false, free = false, background = false, shooting = false, moving = false
  var active = false, exporting = false
  var level = 1
  static let thresholds = [5, 12, 40, 80]
  var threshold: Int { Self.thresholds[level] }
  var notice = ""
  var noticeTimer: Timer?
  var defaults: UserDefaults { .standard }
  static let pink = NSColor(srgbRed: 1, green: 42 / 255, blue: 84 / 255, alpha: 1)
  static let badge = NSColor(srgbRed: 60 / 255, green: 60 / 255, blue: 60 / 255, alpha: 1)
  var ink: NSColor {
    defaults.bool(forKey: "cyan")
      ? .systemTeal : Self.pink
  }
  var factor: CGFloat { defaults.bool(forKey: "physical") ? pixels.sx : 1 }

  init(pixels: Pixels, image: CGImage) {
    self.pixels = pixels
    source = NSImage(cgImage: image, size: pixels.size)
    super.init(frame: CGRect(origin: .zero, size: pixels.size))
  }
  required init?(coder: NSCoder) { fatalError() }
  func message(_ s: String) {
    notice = s
    noticeTimer?.invalidate()
    noticeTimer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: false) { [weak self] _ in
      MainActor.assumeIsolated {
        self?.notice = ""
        self?.needsDisplay = true
      }
    }
    needsDisplay = true
  }
  func distances() -> CGRect {
    if guideMode { return bounds }
    let stops = limits()
    let x = pixels.span(cursor, horizontal: true, threshold: threshold, guides: stops.xs)
    let y = pixels.span(cursor, horizontal: false, threshold: threshold, guides: stops.ys)
    return CGRect(
      x: x.lowerBound, y: y.lowerBound, width: x.upperBound - x.lowerBound,
      height: y.upperBound - y.lowerBound)
  }
  func sizeString(_ rect: CGRect, separator: String = " × ") -> String {
    "\(Int((rect.width*factor).rounded()))\(separator)\(Int((rect.height*factor).rounded()))"
  }
  func line(_ a: CGPoint, _ b: CGPoint, caps: Bool = false, color: NSColor? = nil) {
    let path = NSBezierPath()
    path.move(to: a)
    path.line(to: b)
    if caps {
      let dx: CGFloat = a.x == b.x ? 4 : 0
      let dy: CGFloat = dx == 0 ? 4 : 0
      for p in [a, b] {
        path.move(to: CGPoint(x: p.x - dx, y: p.y - dy))
        path.line(to: CGPoint(x: p.x + dx, y: p.y + dy))
      }
    }
    (color ?? ink).setStroke()
    path.lineWidth = 1
    path.stroke()
  }
  func label(_ s: String, _ p: CGPoint) {
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    let attrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold),
      .foregroundColor: NSColor.white,
    ]
    let text = NSAttributedString(string: s, attributes: attrs)
    let w = ceil(text.size().width) + 18
    let x = max(2, min(bounds.width - w - 2, p.x + w + 12 > bounds.width ? p.x - w - 10 : p.x + 10))
    let y = max(2, min(bounds.height - 26, p.y + 36 > bounds.height ? p.y - 34 : p.y + 10))
    Self.badge.setFill()
    NSBezierPath(roundedRect: CGRect(x: x, y: y, width: w, height: 24), xRadius: 12, yRadius: 12)
      .fill()
    text.draw(at: CGPoint(x: x + 9, y: y + 4))
  }
  func intervals(_ guides: [CGFloat]) -> [(CGFloat, CGFloat)] {
    let sorted = guides.sorted()
    return Array(zip(sorted, sorted.dropFirst()))
  }
  func drawPin(_ pin: Pin) {
    let d = pin.bounds
    let p = pin.point
    line(CGPoint(x: d.minX, y: p.y), CGPoint(x: d.maxX, y: p.y), caps: true)
    line(CGPoint(x: p.x, y: d.minY), CGPoint(x: p.x, y: d.maxY), caps: true)
    label(sizeString(d), p)
  }
  override func draw(_ dirtyRect: NSRect) {
    NSColor.clear.setFill()
    dirtyRect.fill(using: .copy)
    // A fully transparent pixel passes clicks through to the app below.
    // Keep one alpha step for mouse input. Never replace the visible desktop.
    if exporting {
      source.draw(in: bounds)
    } else if !background {
      NSColor(white: 0.5, alpha: 1.0 / 255).setFill()
      dirtyRect.fill(using: .copy)
    }
    for x in xs {
      line(CGPoint(x: x, y: 0), CGPoint(x: x, y: bounds.height), color: Self.guideBlue)
    }
    for y in ys { line(CGPoint(x: 0, y: y), CGPoint(x: bounds.width, y: y), color: Self.guideBlue) }
    for (a, b) in intervals(xs) {
      label(String(Int(((b - a) * factor).rounded())), CGPoint(x: (a + b) / 2 - 30, y: 26))
    }
    for (a, b) in intervals(ys) {
      label(String(Int(((b - a) * factor).rounded())), CGPoint(x: 0, y: (a + b) / 2 - 22))
    }
    for pin in pins { drawPin(pin) }
    for (a, b) in held {
      line(a, b, caps: true)
      label(
        String(Int((hypot(a.x - b.x, a.y - b.y) * factor).rounded())),
        CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2))
    }
    var displayed = boxes
    if let selection { displayed.append(selection) }
    if !exporting && !background, let animatedRect {
      switch animationTarget {
      case .selection where selection != nil: displayed[displayed.count - 1] = animatedRect
      case .box(let i) where savedBoxes.indices.contains(i): displayed[i] = animatedRect
      default: break
      }
    }
    for rect in displayed {
      ink.setStroke()
      NSBezierPath(rect: rect).stroke()
      label(sizeString(rect), CGPoint(x: rect.midX - 45, y: rect.maxY))
    }
    if background, let frozenHover { drawPin(frozenHover) }
    guard active && !background && !exporting else { return }
    let showBlue = guideMode && !shooting && edit == nil && anchor == nil
    if shift || shooting || showBlue {
      let color = showBlue ? Self.guideBlue : ink
      line(CGPoint(x: 0, y: cursor.y), CGPoint(x: bounds.width, y: cursor.y), color: color)
      line(CGPoint(x: cursor.x, y: 0), CGPoint(x: cursor.x, y: bounds.height), color: color)
    }
    if let hover { drawPin(hover) }
    drawHandle()
    if shooting, let anchor {
      NSColor.white.setStroke()
      NSBezierPath(rect: crop(anchor, cursor)).stroke()
    }
    let help =
      shooting ? "Drag to save a PNG  •  Return for full display  •  Esc to cancel" : notice
    if !help.isEmpty { label(help, CGPoint(x: 12, y: 30)) }
  }
  func crop(_ a: CGPoint, _ b: CGPoint) -> CGRect {
    CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
      .integral.intersection(bounds)
  }
  func updateSelection(released: Bool = false) {
    if let anchor, !shooting {
      if pendingPin != nil {
        if hypot(cursor.x - anchor.x, cursor.y - anchor.y) < 3 {
          needsDisplay = true
          return
        }
        pendingPin = nil
        keepSelection()
      }
      selection = pixels.selection(
        anchor, cursor, threshold: threshold, xs: xs, ys: ys, square: shift, snap: released && !free
      )
    }
    needsDisplay = true
  }
  func point(_ event: NSEvent) {
    let p = convert(event.locationInWindow, from: nil)
    let next = CGPoint(x: max(0, min(bounds.width, p.x)), y: max(0, min(bounds.height, p.y)))
    if moving, let start = anchor {
      anchor = CGPoint(
        x: max(0, min(bounds.width, start.x + next.x - cursor.x)),
        y: max(0, min(bounds.height, start.y + next.y - cursor.y)))
    }
    cursor = next
    if edit != nil {
      moveLine()
      return
    }
    shift = event.modifierFlags.contains(.shift)
    updateSelection(released: event.type == .leftMouseUp)
  }
  override func mouseMoved(with event: NSEvent) {
    controller?.focus(self)
    point(event)
  }
  override func mouseDown(with event: NSEvent) {
    controller?.focus(self)
    point(event)
    stopAnimation()
    free = event.type == .rightMouseDown
    let target = hit ?? (free ? rectangleAtCursor : nil)
    if !event.modifierFlags.contains(.command), let line = target {
      edit = Edit(
        line: line, point: cursor, right: free, translate: event.modifierFlags.contains(.option))
      needsDisplay = true
      return
    }
    pendingPin = nil
    if !shooting {
      if free { keepSelection() } else { pendingPin = Pin(point: cursor, bounds: distances()) }
    }
    anchor = cursor
    needsDisplay = true
  }
  override func mouseDragged(with event: NSEvent) { point(event) }
  override func mouseUp(with event: NSEvent) {
    if edit != nil {
      point(event)
      if let e = edit {
        edit = nil
        if e.right { showDeletionMenu(for: e.line) }
        needsDisplay = true
        return
      }
    }
    guard let start = anchor else { return }
    point(event)
    anchor = nil
    moving = false
    if shooting {
      let area = crop(start, cursor)
      if area.width >= 1 && area.height >= 1 { save(area) }
    } else if let pin = pendingPin {
      if guideMode {
        addGuide(vertical: true, point: pin.point)
        addGuide(vertical: false, point: pin.point)
      } else {
        keepSelection()
        if !pins.contains(pin) { pins.append(pin) }
      }
    } else if start == cursor || selection?.isEmpty == true {
      selection = nil
    } else if !free {
      snapDrag = SnapDrag(start: start, end: cursor, square: shift, level: level)
      let raw = pixels.selection(
        start, cursor, threshold: threshold, xs: [], ys: [], square: shift, snap: false)
      animateSnap(from: raw)
    }
    pendingPin = nil
    needsDisplay = true
  }
  override func rightMouseDown(with event: NSEvent) { mouseDown(with: event) }
  override func rightMouseDragged(with event: NSEvent) { mouseDragged(with: event) }
  override func rightMouseUp(with event: NSEvent) { mouseUp(with: event) }
  override func flagsChanged(with event: NSEvent) {
    shift = event.modifierFlags.contains(.shift)
    updateSelection()
  }
  override func keyUp(with event: NSEvent) { if event.keyCode == kVK_Space { moving = false } }
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if edit == nil, event.modifierFlags.contains(.command), event.keyCode == kVK_ANSI_S {
      stopAnimation()
      pendingPin = nil
      shooting = true
      anchor = nil
      needsDisplay = true
      return true
    }
    return super.performKeyEquivalent(with: event)
  }
  func addGuide(vertical: Bool, point: CGPoint) {
    if vertical {
      if !xs.contains(point.x) { xs.append(point.x) }
    } else if !ys.contains(point.y) {
      ys.append(point.y)
    }
  }
  func guide(_ point: CGFloat, _ low: CGFloat, _ high: CGFloat, vertical: Bool) -> CGFloat {
    var nearest = point - low < high - point ? low : high
    for rect in boxes + [selection].compactMap({ $0 }) {
      for edge in vertical ? [rect.minX, rect.maxX] : [rect.minY, rect.maxY] {
        if abs(edge - point) < abs(nearest - point) { nearest = edge }
      }
    }
    return abs(nearest - point) <= 4 ? nearest : point
  }
  override func keyDown(with event: NSEvent) {
    guard !event.isARepeat else { return }
    let modified = event.modifierFlags.contains(.shift)
    defer { needsDisplay = true }
    if event.keyCode == kVK_Escape {
      if shooting {
        shooting = false
        anchor = nil
      } else {
        controller?.close()
      }
      return
    }
    if shooting {
      if event.keyCode == kVK_Return { save(bounds) }
      return
    }
    guard edit == nil else { return }
    switch Int(event.keyCode) {
    case kVK_ANSI_L:
      controller?.toggleLines()
      message(
        controller?.stopAtLines == true ? "Stop at drawn lines on" : "Stop at drawn lines off")
    case kVK_ANSI_B: if anchor == nil { controller?.suspend() }
    case kVK_Space: moving = anchor != nil
    case kVK_ANSI_T: cycleTolerance()
    case kVK_ANSI_G:
      guard anchor == nil else { return }
      controller?.toggleGuides()
      message(guideMode ? "Blue guides • H or V" : "Measure to edges")
    case kVK_ANSI_H:
      if guideMode {
        addGuide(vertical: false, point: cursor)
      } else if modified {
        let d = distances()
        let y = guide(cursor.y, d.minY, d.maxY, vertical: false)
        if !ys.contains(y) { ys.append(y) }
      } else {
        let d = distances()
        held.append((CGPoint(x: d.minX, y: cursor.y), CGPoint(x: d.maxX, y: cursor.y)))
      }
    case kVK_ANSI_V:
      if guideMode {
        addGuide(vertical: true, point: cursor)
      } else if modified {
        let d = distances()
        let x = guide(cursor.x, d.minX, d.maxX, vertical: true)
        if !xs.contains(x) { xs.append(x) }
      } else {
        let d = distances()
        held.append((CGPoint(x: cursor.x, y: d.minY), CGPoint(x: cursor.x, y: d.maxY)))
      }
    case kVK_Delete, kVK_ForwardDelete:
      if modified {
        xs.removeAll()
        ys.removeAll()
      } else {
        pendingPin = nil
        stopAnimation()
        pins.removeAll()
        held.removeAll()
        savedBoxes.removeAll()
        snapDrag = nil
        selection = nil
        anchor = nil
      }
    case kVK_Return, kVK_ANSI_KeypadEnter:
      let value = sizeString(selection ?? distances(), separator: ", ")
      let board = controller?.board ?? NSPasteboard.general
      board.clearContents()
      if board.setString(value, forType: .string) { message("Copied \(value)") }
    default: break
    }
  }
  func png(_ rect: CGRect) -> Data? {
    exporting = true
    defer {
      exporting = false
      needsDisplay = true
    }
    guard let rep = bitmapImageRepForCachingDisplay(in: rect) else { return nil }
    cacheDisplay(in: rect, to: rep)
    return rep.representation(using: .png, properties: [:])
  }
  func save(_ rect: CGRect) {
    shooting = false
    guard let data = png(rect) else {
      message("Capture failed")
      return
    }
    controller?.save(data)
  }
}
