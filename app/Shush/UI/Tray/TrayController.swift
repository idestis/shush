import AppKit
import KeyboardShortcuts
import SwiftUI

/// The menu bar item (template glyph) and its 360 pt glass popover (SPEC §3.2).
/// Click opens the tray; right-click shows a small menu.
final class TrayController: NSObject, NSWindowDelegate, NSMenuDelegate {
  struct Actions {
    let openMixer: () -> Void
    let openSettings: () -> Void
    let checkForUpdates: (() -> Void)?
  }

  private let state: AppState
  private let actions: Actions
  private let item: NSStatusItem
  private var panel: KeyPanel?
  private var height: CGFloat = 400
  private var monitor: Any?

  init(state: AppState, actions: Actions) {
    self.state = state
    self.actions = actions
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    super.init()
    if let button = item.button {
      let image = NSImage(named: "MenuBarIcon")
      image?.isTemplate = true
      image?.accessibilityDescription = "Shush"
      button.image = image
      button.target = self
      button.action = #selector(clicked(_:))
      button.sendAction(on: [.leftMouseUp, .rightMouseUp])
      button.setAccessibilityLabel(String(localized: "Shush"))
      button.setAccessibilityHelp(String(localized: "Per-app volume and output"))
    }
  }

  var isVisible: Bool { panel?.isVisible == true }

  @objc private func clicked(_ sender: NSStatusBarButton) {
    let event = NSApp.currentEvent
    if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
      hide()
      showMenu()
    } else {
      isVisible ? hide() : show()
    }
  }

  func show() {
    let panel = self.panel ?? makePanel()
    self.panel = panel
    state.refresh()
    panel.contentView = NSHostingView(
      rootView: TrayView(
        state: state,
        openMixer: { [weak self] in
          self?.hide()
          self?.actions.openMixer()
        },
        openSettings: { [weak self] in
          self?.hide()
          self?.actions.openSettings()
        },
        onHeight: { [weak self] h in self?.resize(h) }))
    layout()
    panel.makeKeyAndOrderFront(nil)
    item.button?.highlight(true)
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
      guard let self, e.window === self.panel, e.keyCode == 53 else { return e }
      self.hide()
      return nil
    }
  }

  func hide() {
    guard let panel, panel.isVisible else { return }
    panel.orderOut(nil)
    item.button?.highlight(false)
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
    DispatchQueue.main.async { [weak self] in
      guard let self, self.panel?.isVisible == false else { return }
      self.panel?.contentView = nil
    }
  }

  func windowDidResignKey(_ notification: Notification) {
    // A click on the status item itself also resigns key; let `clicked` decide instead of reopening.
    DispatchQueue.main.async { [weak self] in
      guard let self, NSApp.currentEvent?.window !== self.item.button?.window else { return }
      self.hide()
    }
  }

  private func resize(_ h: CGFloat) {
    guard h > 0, abs(h - height) > 0.5 else { return }
    height = h
    layout()
  }

  /// Under the status item, kept on screen.
  private func layout() {
    guard let panel, let button = item.button, let window = button.window else { return }
    let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
    let screen = window.screen ?? NSScreen.main
    let visible = screen?.visibleFrame ?? .zero
    let m = PanelShadow.margin
    let width = Tokens.Size.trayWidth + 2 * m
    let x = min(max(anchor.midX - width / 2, visible.minX + 8 - m), visible.maxX - width + m - 8)
    let top = anchor.minY - 6 + m
    panel.setFrame(NSRect(x: x, y: top - height, width: width, height: height), display: true)
  }

  private func makePanel() -> KeyPanel {
    let p = KeyPanel.make(width: Tokens.Size.trayWidth)
    p.delegate = self
    p.setAccessibilityLabel(String(localized: "Shush"))
    return p
  }

  private func showMenu() {
    let menu = NSMenu()
    let mixer = NSMenuItem(
      title: String(localized: "Open Quick Mixer"), action: #selector(openMixer), keyEquivalent: "")
    mixer.target = self
    menu.addItem(mixer)
    let settings = NSMenuItem(
      title: String(localized: "Settings…"), action: #selector(openSettings), keyEquivalent: ",")
    settings.target = self
    menu.addItem(settings)
    if actions.checkForUpdates != nil {
      let updates = NSMenuItem(
        title: String(localized: "Check for updates…"), action: #selector(checkForUpdates), keyEquivalent: "")
      updates.target = self
      menu.addItem(updates)
    }
    menu.addItem(.separator())
    menu.addItem(
      NSMenuItem(
        title: String(localized: "Quit Shush"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    item.menu = menu
    item.button?.performClick(nil)
    item.menu = nil
  }

  @objc private func openMixer() { actions.openMixer() }
  @objc private func openSettings() { actions.openSettings() }
  @objc private func checkForUpdates() { actions.checkForUpdates?() }
}
