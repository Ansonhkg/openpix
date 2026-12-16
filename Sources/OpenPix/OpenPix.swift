import AppKit
import Carbon.HIToolbox
import ScreenCaptureKit

@main
enum OpenPix {
  @MainActor static func main() {
    let app = NSApplication.shared
    let controller = Controller()
    app.setActivationPolicy(.accessory)
    app.delegate = controller
    withExtendedLifetime(controller) { app.run() }
  }
}

@MainActor
final class Controller: NSObject, NSApplicationDelegate {
  var item: NSStatusItem!
  var shortcut: EventHotKeyRef?, escape: EventHotKeyRef?
  var overlays = [Overlay]()
  var captureTask: Task<Void, Never>?
  static let measureModifiers = UInt32(cmdKey | shiftKey)
  var background = false
  #if DEBUG
    let smoke = CommandLine.arguments.contains("--verify-openpix")
  #else
    let smoke = false
  #endif
  var offline: Bool { smoke && CommandLine.arguments.contains("--offline") }
  lazy var board = smoke ? NSPasteboard.withUniqueName() : NSPasteboard.general
  var timer: Timer?
  func applicationDidFinishLaunching(_ notification: Notification) {
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = NSImage(systemSymbolName: "ruler", accessibilityDescription: "OpenPix")
    var spec = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, ptr in
        guard let ptr, let event else { return OSStatus(eventNotHandledErr) }
        var id = EventHotKeyID()
        GetEventParameter(
          event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, 0,
          nil, &id)
        MainActor.assumeIsolated {
          let owner = Unmanaged<Controller>.fromOpaque(ptr).takeUnretainedValue()
          if id.id == 2 { owner.close() } else { owner.toggle() }
        }
        return noErr
      }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
    if offline { menu() } else { register() }
    NotificationCenter.default.addObserver(
      self, selector: #selector(close), name: NSApplication.didChangeScreenParametersNotification,
      object: nil)
    #if DEBUG
      if smoke { Task { await verify() } }
    #endif
  }
  func applicationWillTerminate(_ notification: Notification) {
    if let shortcut { UnregisterEventHotKey(shortcut) }
    close()
  }
  func register() {
    if let shortcut { UnregisterEventHotKey(shortcut) }
    shortcut = nil
    let status = RegisterEventHotKey(
      UInt32(kVK_ANSI_F), Self.measureModifiers, EventHotKeyID(signature: 0x4f50_4958, id: 1),
      GetApplicationEventTarget(), 0, &shortcut)
    if status != noErr { shortcut = nil }
    menu()
  }
  func menu() {
    let menu = NSMenu()
    func add(_ title: String, _ action: Selector, checked: Bool = false) {
      let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
      entry.target = self
      entry.state = checked ? .on : .off
    }
    let hint = shortcut == nil ? "⇧⌘F unavailable • click to measure" : "⇧⌘F"
    if background {
      add("Resume measurement", #selector(resume))
    } else {
      add(
        overlays.isEmpty ? "Measure    " + hint : "Fade measurements    " + hint, #selector(toggle))
    }
    add("Close overlay", #selector(close))
    menu.addItem(.separator())
    add(
      "Show physical pixels", #selector(units),
      checked: UserDefaults.standard.bool(forKey: "physical"))
    add("Blue guides    G", #selector(toggleGuides), checked: guideMode)
    add("Stop at drawn lines    L", #selector(toggleLines), checked: stopAtLines)
    add("Use teal lines", #selector(color), checked: UserDefaults.standard.bool(forKey: "cyan"))
    menu.addItem(.separator())
    add("Keyboard controls", #selector(help))
    add("Quit OpenPix", #selector(quit))
    item.menu = menu
  }
  @objc func help() {
    alert(
      "Command-Shift-F opens the overlay. Press again to fade measurements and work in other apps. Press once more to resume. Click to pin a measurement. Drag and release to snap. Right-drag for free selection. Shift constrains a square. Each drag keeps previous rectangles.\n\nDrag a white handle to resize one side. Option-drag an edge to move the rectangle. Right-click and select Delete to remove one measurement. L toggles distance limits at drawn lines.\n\nHover over a rectangle and press T to change only its tolerance. G switches to full-screen blue guides. H and V hold distances. Shift-H and Shift-V add guides. Delete clears measurements. Shift-Delete clears guides.\n\nReturn copies dimensions. Command-S saves a screenshot. B keeps the marks visible while you work. Esc clears and closes the overlay."
    )
  }
  @objc func quit() { NSApp.terminate(nil) }
  func flip(_ key: String) {
    let defaults = UserDefaults.standard
    defaults.set(!defaults.bool(forKey: key), forKey: key)
    menu()
    overlays.forEach { $0.needsDisplay = true }
  }
  var guideMode = false
  @objc func toggleGuides() {
    guideMode.toggle()
    menu()
    overlays.forEach { $0.needsDisplay = true }
  }
  private var testStops = true
  var stopAtLines: Bool {
    smoke ? testStops : !UserDefaults.standard.bool(forKey: "ignoreDrawnLines")
  }
  @objc func toggleLines() {
    if smoke {
      testStops.toggle()
      menu()
      overlays.forEach { $0.needsDisplay = true }
    } else {
      flip("ignoreDrawnLines")
    }
  }
  @objc func units() { flip("physical") }
  @objc func color() { flip("cyan") }
  func alert(_ text: String) {
    let a = NSAlert()
    a.messageText = "OpenPix"
    a.informativeText = text
    NSApp.activate(ignoringOtherApps: true)
    a.runModal()
  }
  @objc func close() {
    captureTask?.cancel()
    captureTask = nil
    dismissPanels()
  }
  func dismissPanels() {
    timer?.invalidate()
    timer = nil
    if let escape {
      UnregisterEventHotKey(escape)
      self.escape = nil
    }
    for o in overlays {
      o.stopAnimation()
      o.window?.orderOut(nil)
      o.window?.close()
    }
    overlays.removeAll()
    panels.removeAll()
    background = false
    menu()
  }
  var panels = [Panel]()
  func suspend() {
    background = true
    menu()
    timer?.invalidate()
    for o in overlays {
      o.edit = nil
      o.stopAnimation()
      o.frozenHover = o.hover
      o.background = true
      o.active = false
      o.anchor = nil
      o.shooting = false
      o.window?.orderOut(nil)
      o.window?.ignoresMouseEvents = true
      o.window?.alphaValue = 0.5
      o.window?.orderFrontRegardless()
      o.needsDisplay = true
    }
    RegisterEventHotKey(
      UInt32(kVK_Escape), 0, EventHotKeyID(signature: 0x4f50_4958, id: 2),
      GetApplicationEventTarget(), 0, &escape)
  }
  @objc func toggle() {
    if captureTask != nil {
      captureTask?.cancel()
      captureTask = nil
    } else if overlays.isEmpty || background {
      resume()
    } else {
      suspend()
    }
  }
  @objc func resume() {
    guard captureTask == nil else { return }
    // ScreenCaptureKit authorizes capture itself. Do not gate it on a separate
    // CoreGraphics preflight or issue a second permission request.
    captureTask = Task {
      defer { if !Task.isCancelled { captureTask = nil } }
      do { try await capture() } catch {
        if !Task.isCancelled { alert(captureFailureMessage(error, path: Bundle.main.bundlePath)) }
      }
    }
  }
  func capture() async throws {
    let content = try await SCShareableContent.excludingDesktopWindows(
      false, onScreenWindowsOnly: true)
    let excluded = content.applications.filter {
      $0.processID == ProcessInfo.processInfo.processIdentifier
    }
    var frames = [(NSScreen, CGImage, Pixels)]()
    for screen in NSScreen.screens {
      guard let display = content.displays.first(where: { $0.displayID == screen.id }) else {
        continue
      }
      let filter = SCContentFilter(
        display: display, excludingApplications: excluded, exceptingWindows: [])
      let config = SCStreamConfiguration()
      config.width = Int(screen.frame.width * screen.backingScaleFactor)
      config.height = Int(screen.frame.height * screen.backingScaleFactor)
      config.showsCursor = false
      config.capturesAudio = false
      try Task.checkCancellation()
      let image = try await SCScreenshotManager.captureImage(
        contentFilter: filter, configuration: config)
      guard let p = Pixels(image, size: screen.frame.size) else {
        throw CocoaError(.fileReadCorruptFile)
      }
      frames.append((screen, image, p))
    }
    guard !frames.isEmpty else { throw CocoaError(.fileReadUnknown) }
    try Task.checkCancellation()
    let old = overlays.map { ($0.window?.screen?.id, $0) }
    dismissPanels()
    for (screen, image, pixels) in frames {
      let o = present(screen.frame, image, pixels)
      if let prior = old.first(where: { $0.0 == screen.id })?.1 {
        o.xs = prior.xs
        o.ys = prior.ys
        o.held = prior.held
        o.pins = prior.pins
        o.selection = prior.selection
        o.snapDrag = prior.snapDrag
        o.savedBoxes = prior.savedBoxes
      }
    }
    menu()
    follow()
    timer = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.follow() }
    }
  }
  func present(_ frame: CGRect, _ image: CGImage, _ pixels: Pixels) -> Overlay {
    let o = Overlay(pixels: pixels, image: image)
    o.controller = self
    let panel = Panel(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    panel.animationBehavior = .none
    panel.isReleasedWhenClosed = false
    panel.hidesOnDeactivate = false
    panel.level = .screenSaver
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.acceptsMouseMovedEvents = true
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    panel.contentView = o
    panel.setFrame(frame, display: true)
    panels.append(panel)
    overlays.append(o)
    panel.orderFrontRegardless()
    return o
  }
  func follow() {
    if background || overlays.contains(where: { $0.anchor != nil || $0.edit != nil }) { return }
    let p = NSEvent.mouseLocation
    guard let o = overlays.first(where: { $0.window?.frame.contains(p) == true }), let w = o.window
    else { return }
    focus(o)
    let local = o.convert(w.convertPoint(fromScreen: p), from: nil)
    if local != o.cursor {
      o.cursor = local
      o.needsDisplay = true
    }
  }
  func focus(_ o: Overlay) {
    guard !o.active && !background else { return }
    for other in overlays {
      other.active = false
      other.needsDisplay = true
    }
    o.active = true
    o.window?.makeKeyAndOrderFront(nil)
    o.window?.makeFirstResponder(o)
    o.needsDisplay = true
  }
  func save(_ data: Data) {
    close()
    let dialog = NSSavePanel()
    dialog.allowedContentTypes = [.png]
    dialog.nameFieldStringValue = "OpenPix.png"
    NSApp.activate(ignoringOtherApps: true)
    if dialog.runModal() == .OK, let url = dialog.url {
      do { try data.write(to: url, options: .atomic) } catch { alert(error.localizedDescription) }
    }
  }
}

extension NSScreen {
  var id: CGDirectDisplayID {
    (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
  }
}

func captureFailureMessage(_ error: Error, path: String) -> String {
  let cause = error as NSError
  let detail = "\(cause.domain) (\(cause.code))\n\(path)"
  if cause.domain == SCStreamErrorDomain && cause.code == SCStreamError.Code.userDeclined.rawValue {
    return """
      macOS did not authorize screen capture for this copy of OpenPix.
      Check Screen & System Audio Recording in System Settings. If the entry is for an older signature, remove the old OpenPix entry and add the app below. Quit and reopen OpenPix.

      \(detail)
      """
  }
  return "Cannot capture the display. \(cause.localizedDescription)\n\n\(detail)"
}
