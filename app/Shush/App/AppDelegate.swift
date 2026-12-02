import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
  private let prefs = Preferences()
  private let updater = Updater()
  private var state: AppState?
  private var overlay: OverlayController?
  private var tray: TrayController?
  private var notifier: Notifier?
  private var settings: SettingsWindowController?

  func applicationDidFinishLaunching(_ notification: Notification) {
    installMainMenu()
    if prefs.showInDock { NSApp.setActivationPolicy(.regular) }

    let state = AppState(audio: CoreAudioSystem(), taps: CoreAudioTapFactory(), prefs: prefs)
    self.state = state
    let settings = SettingsWindowController(state: state, updater: updater)
    self.settings = settings
    let overlayModel = OverlayModel(state: state)
    let overlay = OverlayController(model: overlayModel, prefs: prefs)
    overlayModel.onSettings = { [weak self] in
      self?.overlay?.close()
      self?.settings?.show()
    }
    self.overlay = overlay
    notifier = Notifier(state: state)
    tray = TrayController(
      state: state,
      actions: .init(
        openMixer: { [weak self] in self?.overlay?.show() },
        openSettings: { [weak self] in self?.settings?.show() },
        checkForUpdates: updater.isAvailable ? { [weak self] in self?.updater.checkForUpdates() } : nil))
    Hotkeys.install { [weak self] in
      self?.tray?.hide()
      self?.overlay?.toggle()
    }
    state.start()

    if !prefs.onboarded {
      settings.show(.permissions)
      prefs.onboarded = true
    }
  }

  /// Quit: tear down every tap and aggregate device so apps play normally again.
  func applicationWillTerminate(_ notification: Notification) {
    state?.stop()
  }

  /// ⌘Tab back to Shush during a mixer session brings the mixer back.
  func applicationDidBecomeActive(_ notification: Notification) {
    guard let overlay, overlay.inSession, settings?.isVisible != true else { return }
    overlay.resume()
  }

  /// Dock click: the mixer if a session is open, otherwise settings.
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if let overlay, overlay.inSession {
      overlay.resume()
    } else {
      settings?.show()
    }
    return false
  }

  /// An accessory app has no visible menu, but text fields need Edit commands for ⌘C, ⌘V and friends.
  private func installMainMenu() {
    let main = NSMenu()
    let appItem = NSMenuItem()
    appItem.submenu = NSMenu()
    appItem.submenu?.addItem(
      withTitle: String(localized: "Settings…"), action: #selector(openSettings), keyEquivalent: ",")
    appItem.submenu?.addItem(.separator())
    appItem.submenu?.addItem(
      withTitle: String(localized: "Quit Shush"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    main.addItem(appItem)

    let editItem = NSMenuItem()
    let edit = NSMenu(title: String(localized: "Edit"))
    edit.addItem(withTitle: String(localized: "Undo"), action: Selector(("undo:")), keyEquivalent: "z")
    edit.addItem(withTitle: String(localized: "Redo"), action: Selector(("redo:")), keyEquivalent: "Z")
    edit.addItem(.separator())
    edit.addItem(withTitle: String(localized: "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    edit.addItem(withTitle: String(localized: "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(withTitle: String(localized: "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    edit.addItem(
      withTitle: String(localized: "Select all"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    editItem.submenu = edit
    main.addItem(editItem)

    let windowItem = NSMenuItem()
    let window = NSMenu(title: String(localized: "Window"))
    window.addItem(
      withTitle: String(localized: "Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    windowItem.submenu = window
    main.addItem(windowItem)
    NSApp.mainMenu = main
  }

  @objc private func openSettings() { settings?.show() }
}
