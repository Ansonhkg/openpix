#if DEBUG
  import AppKit
  import Carbon.HIToolbox

  extension Controller {
    func verify() async {
      var failed = false
      func check(_ ok: Bool, _ name: String) {
        print(ok ? "PASS" : "FAIL", name)
        if !ok { failed = true }
      }
      if !offline {
        check(
          shortcut != nil && Self.measureModifiers == UInt32(cmdKey | shiftKey),
          "Command-Shift-F registered")
      }
      if CommandLine.arguments.contains("--test-hotkey"), shortcut != nil {
        if CGPreflightPostEventAccess() && CGPreflightScreenCaptureAccess() {
          func pressShortcut() {
            for down in [true, false] {
              let event = CGEvent(
                keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_F), keyDown: down)
              event?.flags = [.maskCommand, .maskShift]
              event?.post(tap: .cghidEventTap)
            }
          }
          pressShortcut()
          for _ in 0..<60 {
            if !overlays.isEmpty { break }
            try? await Task.sleep(for: .milliseconds(50))
          }
          check(!overlays.isEmpty && !background, "System hotkey opens overlay")
          if !overlays.isEmpty {
            try? await Task.sleep(for: .milliseconds(120))
            check(
              panels.allSatisfy { $0.frame == $0.screen?.frame && $0.animationBehavior == .none },
              "Exact display frames without animation")
            pressShortcut()
            for _ in 0..<60 {
              if background { break }
              try? await Task.sleep(for: .milliseconds(50))
            }
            check(
              background && !panels.isEmpty
                && panels.allSatisfy { $0.ignoresMouseEvents && $0.alphaValue == 0.5 },
              "System shortcut fades overlay")
            pressShortcut()
            for _ in 0..<60 {
              if !background && captureTask == nil { break }
              try? await Task.sleep(for: .milliseconds(50))
            }
            check(
              !background && !panels.isEmpty
                && panels.allSatisfy { !$0.ignoresMouseEvents && $0.alphaValue == 1 },
              "System shortcut resumes")
          }
          close()
        } else {
          print("SKIP system hotkey delivery: existing permissions insufficient")
        }
      }
      let c = CGContext(
        data: nil, width: 680, height: 360, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      c.setFillColor(red: 0.095, green: 0.095, blue: 0.095, alpha: 1)
      c.fill(CGRect(x: 0, y: 0, width: 680, height: 360))
      // A faint three-point surround is visible at the lowest tolerance.
      c.setFillColor(red: 0.126, green: 0.126, blue: 0.126, alpha: 1)
      c.fill(CGRect(x: 132, y: 161, width: 416, height: 38))
      c.setFillColor(red: 0.27, green: 0.34, blue: 0.47, alpha: 1)
      c.fill(CGRect(x: 135, y: 164, width: 410, height: 32))
      // An off-centre mark detects vertical inversion in the flipped view.
      c.fill(CGRect(x: 585, y: 286, width: 44, height: 32))
      let image = c.makeImage()!
      let frame = CGRect(x: 120, y: 150, width: 680, height: 360)
      let o = present(frame, image, Pixels(image, size: frame.size)!)
      focus(o)
      let w = o.window!
      func mouse(_ type: NSEvent.EventType, _ x: Int, _ y: Int, _ flags: NSEvent.ModifierFlags = [])
      {
        let e = NSEvent.mouseEvent(
          with: type, location: CGPoint(x: x, y: 360 - y), modifierFlags: flags, timestamp: 0,
          windowNumber: w.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        w.sendEvent(e)
      }
      func key(_ code: Int, _ chars: String, _ flags: NSEvent.ModifierFlags = []) {
        let e = NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
          windowNumber: w.windowNumber, context: nil, characters: chars,
          charactersIgnoringModifiers: chars, isARepeat: false, keyCode: UInt16(code))!
        if !w.performKeyEquivalent(with: e) { w.sendEvent(e) }
      }
      // Composite synthetic previews off-screen, as the real desktop would.
      func preview(_ overlay: Overlay) -> NSBitmapImageRep? {
        guard let layer = overlay.bitmapImageRepForCachingDisplay(in: overlay.bounds),
          let result = overlay.bitmapImageRepForCachingDisplay(in: overlay.bounds),
          let graphics = NSGraphicsContext(bitmapImageRep: result)
        else { return nil }
        overlay.cacheDisplay(in: overlay.bounds, to: layer)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = graphics
        overlay.source.draw(in: overlay.bounds)
        layer.draw(
          in: overlay.bounds, from: .zero, operation: .sourceOver, fraction: 1,
          respectFlipped: false, hints: nil)
        return result
      }
      if let layer = o.bitmapImageRepForCachingDisplay(in: o.bounds) {
        o.cacheDisplay(in: o.bounds, to: layer)
        let alpha =
          layer.colorAt(x: layer.pixelsWide / 2, y: layer.pixelsHigh / 2)?.alphaComponent ?? 1
        check(alpha > 0 && alpha < 0.01, "Desktop visible through overlay with mouse input")
      } else {
        check(false, "Overlay bitmap")
      }
      func render(_ name: String) {
        guard let rep = preview(o) else {
          failed = true
          return
        }
        do {
          try rep.representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: name + ".png"))
        } catch { failed = true }
      }
      func dragLine(_ x: Int, _ y: Int, _ toX: Int, _ toY: Int) {
        mouse(.mouseMoved, x, y)
        mouse(.leftMouseDown, x, y)
        mouse(.leftMouseDragged, toX, toY)
        mouse(.leftMouseUp, toX, toY)
      }
      func erase(_ x: Int, _ y: Int) {
        mouse(.rightMouseDown, x, y)
        mouse(.rightMouseUp, x, y)
      }
      mouse(.mouseMoved, 100, 100)
      key(kVK_ANSI_V, "v")
      mouse(.mouseMoved, 550, 100)
      key(kVK_ANSI_V, "v")
      mouse(.mouseMoved, 300, 100)
      check(
        o.distances().minX == 100 && o.distances().maxX == 550,
        "Vertical distances stop horizontal measurements")
      key(kVK_ANSI_H, "h")
      check(
        o.held.last?.0 == CGPoint(x: 100, y: 100) && o.held.last?.1 == CGPoint(x: 550, y: 100),
        "H ends exactly at prior lines")
      mouse(.mouseMoved, 300, 125)
      check(o.distances().minY == 100, "Horizontal distance stops vertical measurement")
      mouse(.mouseMoved, 60, 125)
      check(o.distances().minY == 0, "Short segment does not extend past its ends")
      mouse(.mouseMoved, 300, 100)
      key(kVK_ANSI_L, "l")
      check(!stopAtLines && o.distances().width == 680, "L disables drawn barriers")
      key(kVK_ANSI_L, "l")
      o.notice = ""
      check(
        stopAtLines && o.hit?.target == .distance(2), "L restores barriers and hover finds line")
      render("handle")
      if let rep = preview(o),
        let color = rep.colorAt(
          x: Int(w.backingScaleFactor) * 300, y: Int(w.backingScaleFactor) * 100)?.usingColorSpace(
            .sRGB)
      {
        check(
          color.redComponent > 0.9 && color.greenComponent > 0.9 && color.blueComponent > 0.9,
          "White handle on hover")
      } else {
        check(false, "White handle")
      }
      dragLine(300, 100, 300, 125)
      check(
        o.held.last?.0 == CGPoint(x: 100, y: 125) && o.held.last?.1 == CGPoint(x: 550, y: 125),
        "Drag line keeps length")
      erase(300, 125)
      check(
        o.held.count == 2 && o.held[0].0.x == 100 && o.held[1].0.x == 550,
        "Right click deletes one distance")
      mouse(.mouseMoved, 320, 100)
      key(kVK_ANSI_V, "V", .shift)
      dragLine(320, 75, 400, 75)
      check(o.xs == [400], "Drag vertical guide")
      erase(400, 75)
      check(o.xs.isEmpty && o.held.count == 2, "Delete just one guide")
      key(kVK_Delete, "\u{7f}")
      mouse(.mouseMoved, 230, 180)
      mouse(.leftMouseDown, 230, 180)
      mouse(.leftMouseUp, 230, 180)
      erase(260, 180)
      check(
        o.pins.isEmpty && o.held.count == 1 && o.held.first?.0.x == 230,
        "Remove only the targeted pin arm")
      key(kVK_Delete, "\u{7f}")
      mouse(.mouseMoved, 230, 180)
      check(o.distances() == CGRect(x: 135, y: 164, width: 410, height: 32), "Pointer dimensions")
      render("hover")
      mouse(.leftMouseDown, 230, 180)
      mouse(.leftMouseUp, 231, 181)
      mouse(.mouseMoved, 600, 55)
      check(
        o.pins.first?.point == CGPoint(x: 230, y: 180)
          && o.pins.first?.bounds.size == CGSize(width: 410, height: 32),
        "Click pins both distances at original pointer")
      for _ in 0..<2 {
        mouse(.leftMouseDown, 600, 55)
        mouse(.leftMouseUp, 600, 55)
      }
      check(
        o.pins.count == 2 && o.pins.last?.bounds.size == CGSize(width: 44, height: 32),
        "Multiple pins and duplicate suppression")
      render("pins")
      mouse(.leftMouseDown, 120, 150)
      mouse(.leftMouseDragged, 550, 200)
      mouse(.leftMouseUp, 550, 200)
      check(o.pins.count == 2 && o.selection != nil, "Drag preserves pins")
      key(kVK_Delete, "\u{7f}")
      check(o.pins.isEmpty && o.selection == nil, "Delete clears pins")
      if let data = o.png(CGRect(x: 570, y: 30, width: 80, height: 60)),
        let bitmap = NSBitmapImageRep(data: data),
        let color = bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?
          .usingColorSpace(.deviceRGB)
      {
        check(color.blueComponent > 0.35, "Top edge orientation")
      } else {
        check(false, "Top edge orientation")
      }
      mouse(.mouseMoved, 30, 180)
      check(o.distances().width == 135, "Pointer update")
      key(kVK_ANSI_T, "t")
      check(o.level == 2, "Tolerance")
      o.notice = ""
      key(kVK_ANSI_H, "h")
      key(kVK_ANSI_V, "v")
      check(o.held.count == 2, "Held distances")
      key(kVK_ANSI_H, "H", .shift)
      key(kVK_ANSI_V, "V", .shift)
      check(o.xs == [30] && o.ys == [180], "Guide positions")
      mouse(.mouseMoved, 133, 180)
      key(kVK_ANSI_V, "V", .shift)
      check(
        o.intervals(o.xs).first?.1 == 135 && o.intervals(o.xs).first?.0 == 30,
        "Guide snap and spacing")
      mouse(.mouseMoved, 85, 180)
      check(o.distances().width == 105, "Guide limits")
      key(kVK_Delete, "\u{7f}")
      key(kVK_Delete, "\u{7f}", .shift)
      check(o.held.isEmpty && o.xs.isEmpty && o.ys.isEmpty, "Clear")
      let change = NSEvent.keyEvent(
        with: .flagsChanged, location: .zero, modifierFlags: .shift, timestamp: 0,
        windowNumber: w.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
        isARepeat: false, keyCode: UInt16(kVK_Shift))!
      w.sendEvent(change)
      check(o.shift, "Standalone Shift")
      mouse(.leftMouseDown, 100, 100, .shift)
      mouse(.leftMouseDragged, 200, 140, .shift)
      check(o.selection?.size == CGSize(width: 100, height: 100) && o.shift, "Shift drag")
      mouse(.leftMouseUp, 200, 140, .shift)
      check(o.selection != nil && o.selection?.width == o.selection?.height, "Square after release")
      mouse(.rightMouseDown, 130, 160)
      mouse(.rightMouseDragged, 549, 200)
      mouse(.rightMouseUp, 549, 200)
      check(o.selection?.size == CGSize(width: 419, height: 40), "Free drag")
      for _ in 0..<4 { key(kVK_ANSI_T, "t") }
      check(o.selection?.size == CGSize(width: 419, height: 40), "T preserves free selection")
      erase(250, 160)
      check(o.selection == nil, "Right click deletes a rectangle")
      mouse(.leftMouseDown, 130, 160)
      mouse(.leftMouseDragged, 549, 200)
      check(
        o.selection == CGRect(x: 130, y: 160, width: 419, height: 40),
        "Drag follows pointer until release")
      mouse(.leftMouseUp, 549, 200)
      check(o.selection == CGRect(x: 135, y: 164, width: 410, height: 32), "Snap")
      if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
        check(o.animatedRect?.width == 419, "Snap starts at release bounds")
        try? await Task.sleep(for: .milliseconds(50))
        check(
          (o.animatedRect?.width ?? 0) > 410 && (o.animatedRect?.width ?? 419) < 419,
          "Intermediate snap frame")
        try? await Task.sleep(for: .milliseconds(180))
        check(o.animatedRect == nil && o.snapTimer == nil, "Snap animation finishes")
      } else {
        check(o.animatedRect == nil, "Reduce Motion skips animation")
      }
      mouse(.mouseMoved, 310, 164)
      render("rectangle-handle")
      dragLine(310, 164, 330, 184)
      check(
        o.selection == CGRect(x: 155, y: 184, width: 410, height: 32),
        "Move snapped rectangle as a unit")
      dragLine(330, 184, 310, 164)
      mouse(.mouseMoved, 300, 180)
      key(kVK_ANSI_T, "t")
      key(kVK_ANSI_T, "t")
      check(
        o.selection == CGRect(x: 132, y: 161, width: 416, height: 38),
        "T expands released snap to shadow after pointer moves")
      try? await Task.sleep(for: .milliseconds(200))
      render("tolerance-low")
      key(kVK_ANSI_T, "t")
      check(
        o.selection == CGRect(x: 135, y: 164, width: 410, height: 32),
        "T drops shadow using original drag")
      try? await Task.sleep(for: .milliseconds(200))
      render("tolerance-normal")
      key(kVK_ANSI_T, "t")
      check(
        o.level == 2 && o.selection?.width == 410, "Tolerance cycle returns to original selection")
      key(kVK_Return, "\r")
      check(board.string(forType: .string) == "410, 32", "Copy to isolated pasteboard")
      board.releaseGlobally()
      key(kVK_ANSI_S, "s", .command)
      check(o.shooting, "Screenshot tool")
      key(kVK_Escape, "\u{1b}")
      check(!o.shooting && !overlays.isEmpty, "Cancel screenshot")
      if let data = o.png(CGRect(x: 60, y: 65, width: 560, height: 200)),
        let bitmap = NSBitmapImageRep(data: data)
      {
        let scale = Int(w.backingScaleFactor)
        check(bitmap.pixelsWide == 560 * scale && bitmap.pixelsHigh == 200 * scale, "PNG crop")
        let inside = bitmap.colorAt(x: 220 * scale, y: 115 * scale)?.usingColorSpace(.deviceRGB)
        let outside = bitmap.colorAt(x: 10 * scale, y: 10 * scale)?.usingColorSpace(.deviceRGB)
        check((inside?.blueComponent ?? 0) > (outside?.blueComponent ?? 1) + 0.2, "PNG content")
        try? data.write(to: URL(fileURLWithPath: "selection.png"))
      } else {
        check(false, "PNG crop")
      }
      mouse(.leftMouseDown, 30, 30, .command)
      mouse(.leftMouseDragged, 60, 60, .command)
      mouse(.leftMouseUp, 60, 60, .command)
      check(o.boxes.first?.width == 410 && o.selection?.width == 30, "Multiple objects")
      dragLine(320, 164, 330, 174)
      check(
        o.boxes.first?.minY == 174 && o.selection?.width == 30,
        "Move earlier box without disturbing newest")
      erase(330, 174)
      check(o.boxes.isEmpty && o.selection?.width == 30, "Delete earlier box")
      mouse(.leftMouseDown, 130, 160)
      mouse(.leftMouseUp, 549, 200)
      key(kVK_ANSI_V, "V", .shift)
      check(o.xs == [545], "Guide snaps to selection before suspend")
      key(kVK_ANSI_B, "b")
      check(background && w.ignoresMouseEvents && !o.xs.isEmpty && escape != nil, "Background mode")
      if !offline && CGPreflightScreenCaptureAccess() {
        do {
          try await capture()
          check(
            overlays.contains(where: { $0.xs == [545] && $0.selection?.width == 410 }),
            "Resume preserves guides and size")
          check(
            overlays.count == NSScreen.screens.count && overlays.contains(where: { $0.active }),
            "Live displays: \(overlays.count)")
          check(
            overlays.allSatisfy { $0.level == 1 && $0.pixels.sx == $0.window?.backingScaleFactor },
            "Reset and native scale")
          check(overlays.contains(where: { $0.window?.isKeyWindow == true }), "Key panel")
          if let window = overlays.first(where: { $0.active })?.window {
            let e = NSEvent.keyEvent(
              with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
              windowNumber: window.windowNumber, context: nil, characters: "\u{1b}",
              charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: UInt16(kVK_Escape))!
            window.sendEvent(e)
            check(overlays.isEmpty, "Escape")
          }
        } catch {
          print("Capture error", error)
          failed = true
        }
      } else {
        print("SKIP live capture (offline or permission unavailable)")
      }
      close()
      // Check the actual composited colors after another label has drawn white text.
      c.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
      c.fill(CGRect(origin: .zero, size: frame.size))
      c.setFillColor(red: 0.44, green: 0.70, blue: 0.98, alpha: 1)
      c.fill(CGRect(x: 239, y: 96, width: 202, height: 168))
      let blue = c.makeImage()!
      let view = present(frame, blue, Pixels(blue, size: frame.size)!)
      focus(view)
      view.cursor = CGPoint(x: 330, y: 180)
      view.held = [(CGPoint(x: 35, y: 58), CGPoint(x: 160, y: 58))]
      check(view.sizeString(view.distances()) == "202 × 168", "Blue rectangle hover")
      if let rep = preview(view) {
        let scale = CGFloat(rep.pixelsWide) / frame.width
        func matches(_ x: Int, _ y: Int, _ expected: [Int]) -> Bool {
          // Preserve the display profile when sampling the rendered bitmap.
          let area = CGRect(x: CGFloat(x) * scale, y: CGFloat(y) * scale, width: 1, height: 1)
          guard let pixel = rep.cgImage?.cropping(to: area),
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
              data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
              space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
            let data = context.data
          else { return false }
          context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
          let rgb = (0..<3).map { Int(data.load(fromByteOffset: $0, as: UInt8.self)) }
          print("RGB", x, y, rgb)
          return zip(rgb, expected).allSatisfy { abs($0 - $1) <= 4 }
        }
        check(matches(290, 180, [255, 42, 84]), "Pink horizontal line")
        check(matches(330, 130, [255, 42, 84]), "Pink vertical line")
        check(matches(345, 202, [60, 60, 60]), "Gray badge")
        do {
          try rep.representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: "blue.png"))
        } catch { failed = true }
      } else {
        check(false, "Blue render")
      }
      view.pins = [
        Overlay.Pin(
          point: CGPoint(x: 60, y: 40), bounds: CGRect(x: 10, y: 10, width: 110, height: 80))
      ]
      view.xs = [150]
      let visible = view.hover
      let panel = view.window!
      let testPoint = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
      toggle()
      try? await Task.sleep(for: .milliseconds(100))
      check(
        background && panel.isVisible && panel.alphaValue == 0.5 && !panel.isKeyWindow,
        "Shortcut leaves dimmed panel visible")
      check(
        visible != nil && view.frozenHover == visible && view.pins.count == 1 && view.xs == [150]
          && view.held.count == 1, "Hover, pin, guide and held distance survive")
      check(
        panel.ignoresMouseEvents
          && NSWindow.windowNumber(at: testPoint, belowWindowWithWindowNumber: 0)
            != panel.windowNumber,
        "Mouse target passes through")
      close()
      check(overlays.isEmpty && panels.isEmpty && escape == nil, "Close removes faded overlay")
      exit(failed ? 1 : 0)
    }
  }
#endif
