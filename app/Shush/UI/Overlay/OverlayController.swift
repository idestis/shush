import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Hosts the Quick Mixer in a floating panel centred on the pointer's screen, 118 pt below the top
/// (SPEC §3.1).
///
/// While a mixer session is open, Shush is a regular app so it shows up in ⌘Tab: clicking away hides
/// the panel, and switching back to Shush (⌘Tab or the Dock) brings it back as it was. Esc or the
/// shortcut ends the session and Shush goes back to being a menu bar agent.
final class OverlayController: NSObject, NSWindowDelegate {
  let model: OverlayModel
  private let prefs: Preferences
  private var panel: KeyPanel?
  private var monitor: Any?
  private var focusToken = 0
  private var height: CGFloat = 300
  /// The mixer was opened and not dismissed with Esc or the shortcut.
  private(set) var inSession = false

  init(model: OverlayModel, prefs: Preferences) {
    self.model = model
    self.prefs = prefs
    super.init()
    model.onClose = { [weak self] in self?.close() }
  }

  var isVisible: Bool { panel?.isVisible == true }

  /// The shortcut: open, or end the session if the mixer is in front.
  func toggle() { isVisible ? close() : show() }

  /// Opens the mixer fresh (empty search, first row).
  func show() {
    model.reset()
    present()
  }

  /// Brings back a hidden session as it was, after ⌘Tab or a Dock click.
  func resume() {
    guard inSession, !isVisible else { return }
    present()
  }

  /// Ends the session: hides the panel and leaves ⌘Tab.
  func close() {
    inSession = false
    hide()
    model.state.clearUndo()
    if !prefs.showInDock { NSApp.setActivationPolicy(.accessory) }
  }

  private func present() {
    let panel = self.panel ?? makePanel()
    self.panel = panel
    inSession = true
    if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
    model.state.refresh()
    focusToken += 1
    panel.contentView = NSHostingView(
      rootView: OverlayView(model: model, focusToken: focusToken) { [weak self] h in self?.resize(h) })
    layout()
    NSApp.activate()
    panel.makeKeyAndOrderFront(nil)
    installMonitor()
    NSAccessibility.post(element: panel, notification: .created)
  }

  /// Hides the panel but keeps the session, so ⌘Tab can bring it back.
  func hide() {
    guard let panel, panel.isVisible else { return }
    panel.orderOut(nil)
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
    // Drop the SwiftUI tree while hidden (no meter timelines running), but not inside the closing event.
    DispatchQueue.main.async { [weak self] in
      guard let self, self.panel?.isVisible == false else { return }
      self.panel?.contentView = nil
    }
  }

  func windowDidResignKey(_ notification: Notification) { hide() }

  private var shrink: DispatchWorkItem?

  /// Growing resizes at once so the reveal has room. Shrinking waits for the collapse animation,
  /// or the window would clip the content before it has faded out.
  private func resize(_ h: CGFloat) {
    guard h > 0 else { return }
    shrink?.cancel()
    shrink = nil
    guard abs(h - height) > 0.5 else { return }
    if h > height || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      height = h
      layout()
      return
    }
    let work = DispatchWorkItem { [weak self] in
      self?.height = h
      self?.layout()
    }
    shrink = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
  }

  /// Top edge fixed while the content grows or shrinks.
  private func layout() {
    guard let panel else { return }
    let screen: NSScreen? =
      switch prefs.overlayScreen {
      case .mouse: NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
      case .main: NSScreen.screens.first ?? NSScreen.main
      }
    let frame = screen?.frame ?? .zero
    let visible = screen?.visibleFrame ?? .zero
    let m = PanelShadow.margin
    let width = Tokens.Size.overlayWidth + 2 * m
    let top = min(frame.maxY - Tokens.Size.overlayTopOffset, visible.maxY - 8) + m
    let h = min(height, visible.height + 2 * m)
    panel.setFrame(NSRect(x: frame.midX - width / 2, y: top - h, width: width, height: h), display: true)
  }

  private func makePanel() -> KeyPanel {
    let p = KeyPanel.make(width: Tokens.Size.overlayWidth)
    p.delegate = self
    p.setAccessibilityLabel(String(localized: "Quick Mixer"))
    return p
  }

  private func installMonitor() {
    guard monitor == nil else { return }
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
      guard let self, e.window === self.panel, let key = Self.key(for: e) else { return e }
      return self.model.handle(key) ? nil : e
    }
  }

  /// Key events → the overlay keyboard map (SPEC §3.1). Everything else goes to the search field.
  static func key(for e: NSEvent) -> MixerKeys.Key? {
    let flags = e.modifierFlags.intersection([.command, .option, .control, .shift])
    let option = flags == .option
    switch Int(e.keyCode) {
    case kVK_UpArrow: return .up
    case kVK_DownArrow: return .down
    case kVK_LeftArrow: return .left
    case kVK_RightArrow: return .right
    case kVK_Return, kVK_ANSI_KeypadEnter: return .toggleExpand
    case kVK_Escape: return .escape
    case kVK_ANSI_M where option: return .mute
    case kVK_ANSI_S where option: return .solo
    case kVK_ANSI_D where option: return .picker
    case kVK_ANSI_Z where flags == .command: return .undo
    default:
      let digits: [Int: Int] = [
        kVK_ANSI_1: 0, kVK_ANSI_2: 1, kVK_ANSI_3: 2, kVK_ANSI_4: 3, kVK_ANSI_5: 4, kVK_ANSI_6: 5, kVK_ANSI_7: 6,
        kVK_ANSI_8: 7, kVK_ANSI_9: 8,
      ]
      if option, let n = digits[Int(e.keyCode)] { return .route(n) }
      return nil
    }
  }
}
