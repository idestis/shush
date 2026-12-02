import AppKit
import Carbon.HIToolbox
import KeyboardShortcuts
import SwiftUI

enum SettingsTab: String, Hashable, CaseIterable {
  case general, apps, devices, permissions, about

  var title: String {
    switch self {
    case .general: String(localized: "General")
    case .apps: String(localized: "Apps")
    case .devices: String(localized: "Devices")
    case .permissions: String(localized: "Permissions")
    case .about: String(localized: "About")
    }
  }

  var symbol: String {
    switch self {
    case .general: "gearshape"
    case .apps: "square.grid.2x2"
    case .devices: "hifispeaker.2"
    case .permissions: "lock.shield"
    case .about: "info.circle"
    }
  }
}

@Observable
@MainActor
final class SettingsNav {
  var tab: SettingsTab = .general
}

/// Settings (SPEC §3.3) in the same dark glass as the Quick Mixer: header, section chips, grouped rows.
struct SettingsView: View {
  @Bindable var nav: SettingsNav
  let state: AppState
  let updater: Updater
  let close: () -> Void

  static let size = CGSize(width: 580, height: 540)

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      header
      tabs
      ScrollView(.vertical, showsIndicators: false) {
        Group {
          switch nav.tab {
          case .general: GeneralSettings(prefs: state.prefs, updater: updater)
          case .apps: AppsSettings(state: state)
          case .devices: DevicesSettings(state: state)
          case .permissions: PermissionsSettings()
          case .about: AboutSettings()
          }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
      }
      .frame(maxHeight: .infinity)
      footer
    }
    .padding(20)
    .frame(width: Self.size.width, height: Self.size.height)
    .glassPanel(radius: Tokens.Radius.panel)
    .environment(\.colorScheme, .dark)
    .tint(Tokens.Color.selection)
    .panelShadow()
  }

  private var header: some View {
    HStack(spacing: 10) {
      Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 28, height: 28).accessibilityHidden(true)
      // Wordmark: coral is a brand colour, used here only for the period.
      (Text("shush").foregroundColor(.white) + Text(".").foregroundColor(Color(hex: 0xFF6B5E)))
        .font(.system(size: 20, weight: .heavy))
        .tracking(-0.8)
        .accessibilityLabel("Shush")
      Text(String(localized: "Settings"))
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(Tokens.Color.secondary)
        .padding(.horizontal, 10).padding(.vertical, 3)
        .background(Tokens.Color.control, in: Capsule())
      Spacer()
      Button(action: close) {
        Image(systemName: "xmark")
          .font(.system(size: 12, weight: .bold))
          .foregroundStyle(Tokens.Color.secondary)
          .frame(width: 28, height: 28)
          .background(Tokens.Color.control, in: Circle())
          .contentShape(Circle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(String(localized: "Close settings"))
    }
  }

  private var tabs: some View {
    HStack(spacing: 6) {
      ForEach(Array(SettingsTab.allCases.enumerated()), id: \.element) { index, tab in
        let on = nav.tab == tab
        Button {
          nav.tab = tab
        } label: {
          HStack(spacing: 6) {
            Image(systemName: tab.symbol).font(.system(size: 12, weight: .semibold))
            Text(tab.title)
          }
          .font(Tokens.Font.chip)
          .foregroundStyle(on ? Tokens.Color.segmentSelectedText : .white)
          .padding(.horizontal, 12)
          .frame(height: Tokens.Size.chipHeight)
          .background(on ? Tokens.Color.segmentSelected : Tokens.Color.control, in: Capsule())
          .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(String(localized: "Command \(index + 1)"))
      }
    }
  }

  private var footer: some View {
    HStack(spacing: 14) {
      KeyHint(keys: "⌘1–5", label: String(localized: "sections"))
      KeyHint(keys: "tab", label: String(localized: "next control"))
      KeyHint(keys: "esc", label: String(localized: "close"))
      Spacer()
    }
    .padding(.horizontal, 4)
  }
}

// MARK: - Building blocks

/// A rounded group of rows, like System Settings, in Shush's glass.
struct SettingsGroup<Content: View>: View {
  var title: String?
  var footnote: String?
  @ViewBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      if let title {
        Text(title.uppercased())
          .font(.system(size: 11, weight: .semibold)).tracking(0.6)
          .foregroundStyle(Tokens.Color.secondary)
          .padding(.horizontal, 6)
          .accessibilityAddTraits(.isHeader)
      }
      VStack(spacing: 0) { content }
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.07)))
      if let footnote {
        Text(footnote).font(.system(size: 12)).foregroundStyle(Tokens.Color.tertiary).padding(.horizontal, 6)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(.bottom, 14)
  }
}

/// Label (+ caption) on the left, control on the right.
struct SettingsRow<Trailing: View>: View {
  let title: String
  var caption: String?
  var divider = true
  @ViewBuilder let trailing: Trailing

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 2) {
          Text(title).font(.system(size: 14, weight: .medium)).foregroundStyle(.white)
          if let caption {
            Text(caption).font(.system(size: 12)).foregroundStyle(Tokens.Color.tertiary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
        Spacer(minLength: 12)
        trailing
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 11)
      if divider { Divider().overlay(Color.white.opacity(0.06)).padding(.leading, 14) }
    }
  }
}

/// Two or three choices as a small segmented pill, matching the output picker.
struct SettingsChoice<Value: Hashable>: View {
  @Binding var selection: Value
  let options: [(Value, String)]
  let label: String

  var body: some View {
    HStack(spacing: 2) {
      ForEach(options, id: \.0) { value, title in
        let on = value == selection
        Button {
          selection = value
        } label: {
          Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(on ? Tokens.Color.segmentSelectedText : .white)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(on ? Tokens.Color.segmentSelected : .clear, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
      }
    }
    .padding(3)
    .background(Tokens.Color.segmentTrack, in: Capsule())
    .accessibilityElement(children: .contain)
    .accessibilityLabel(label)
  }
}

/// A flat pill button for actions inside rows.
struct PillButton: View {
  let title: String
  var prominent = false
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .frame(height: 28)
        .background(prominent ? Tokens.Color.selection : Tokens.Color.control, in: Capsule())
        .contentShape(Capsule())
    }
    .buttonStyle(.plain)
  }
}

// MARK: - General

struct GeneralSettings: View {
  @Bindable var prefs: Preferences
  let updater: Updater
  @State private var openAtLogin = LoginItem.isEnabled
  @State private var autoUpdate = false

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      SettingsGroup(title: String(localized: "Quick Mixer")) {
        SettingsRow(
          title: String(localized: "Shortcut"),
          caption: String(localized: "Opens and closes the Quick Mixer from any app")
        ) {
          KeyboardShortcuts.Recorder(for: .toggleQuickMixer).fixedSize()
            .accessibilityLabel(String(localized: "Quick Mixer shortcut"))
        }
        SettingsRow(title: String(localized: "Open on"), divider: false) {
          SettingsChoice(
            selection: $prefs.overlayScreen,
            options: [(.mouse, String(localized: "Screen with pointer")), (.main, String(localized: "Main screen"))],
            label: String(localized: "Open the Quick Mixer on"))
        }
      }
      SettingsGroup(title: String(localized: "App")) {
        SettingsRow(title: String(localized: "Open at login")) {
          Toggle("", isOn: $openAtLogin).toggleStyle(.switch).labelsHidden()
            .onChange(of: openAtLogin) { LoginItem.set(openAtLogin) }
            .accessibilityLabel(String(localized: "Open at login"))
        }
        SettingsRow(title: String(localized: "Show in Dock"), divider: updater.isAvailable) {
          Toggle("", isOn: $prefs.showInDock).toggleStyle(.switch).labelsHidden()
            .onChange(of: prefs.showInDock) {
              NSApp.setActivationPolicy(prefs.showInDock ? .regular : .accessory)
            }
            .accessibilityLabel(String(localized: "Show in Dock"))
        }
        if updater.isAvailable {
          SettingsRow(title: String(localized: "Check for updates automatically"), divider: false) {
            HStack(spacing: 10) {
              PillButton(title: String(localized: "Check now")) { updater.checkForUpdates() }
              Toggle("", isOn: $autoUpdate).toggleStyle(.switch).labelsHidden()
                .onChange(of: autoUpdate) { updater.checksAutomatically = autoUpdate }
                .accessibilityLabel(String(localized: "Check for updates automatically"))
            }
          }
        }
      }
    }
    .onAppear { autoUpdate = updater.checksAutomatically }
  }
}

// MARK: - Apps

struct AppsSettings: View {
  let state: AppState

  var body: some View {
    let ids = state.prefs.apps.keys.sorted { name(of: $0).localizedStandardCompare(name(of: $1)) == .orderedAscending }
    SettingsGroup(
      title: String(localized: "Remembered apps"),
      footnote: String(
        localized:
          "Shush applies these again whenever the app plays. Forget puts an app back to 100%, unmuted, on the default output."
      )
    ) {
      if ids.isEmpty {
        SettingsRow(
          title: String(localized: "No apps yet"),
          caption: String(localized: "Apps you change in the Quick Mixer or the tray show up here."),
          divider: false
        ) { EmptyView() }
      }
      ForEach(Array(ids.enumerated()), id: \.element) { index, id in
        HStack(spacing: 12) {
          AppIcon(name: name(of: id), bundlePath: path(of: id), size: 28)
          SettingsRow(title: name(of: id), caption: summary(state.prefs.pref(for: id)), divider: false) {
            PillButton(title: String(localized: "Forget")) { state.forget(id) }
              .accessibilityLabel(String(localized: "Forget \(name(of: id))"))
          }
          .padding(.leading, -14)
        }
        .padding(.leading, 14)
        if index < ids.count - 1 { Divider().overlay(Color.white.opacity(0.06)).padding(.leading, 54) }
      }
    }
  }

  private func path(of id: String) -> String? {
    state.rows.first { $0.id == id }?.bundlePath ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?.path
  }

  private func name(of id: String) -> String {
    if let row = state.rows.first(where: { $0.id == id }) { return row.name }
    if let path = path(of: id) { return AppGrouping.displayName(ofBundle: path) }
    return id
  }

  private func summary(_ p: AppPref) -> String {
    var parts = [p.muted ? String(localized: "Muted") : p.volume.percent]
    if let uid = p.deviceUID {
      parts.append(state.device(uid)?.name ?? String(localized: "Device not connected"))
    }
    return parts.joined(separator: " · ")
  }
}

// MARK: - Devices

struct DevicesSettings: View {
  @Bindable var prefs: Preferences
  let state: AppState

  init(state: AppState) {
    self.state = state
    prefs = state.prefs
  }

  var body: some View {
    let devices = DevicePresentation.ordered(state.allDevices, order: prefs.deviceOrder, hidden: [])
    SettingsGroup(
      title: String(localized: "Outputs"),
      footnote: String(
        localized:
          "The order sets ⌥1…⌥9 in the Quick Mixer. Hidden devices don't show up in pickers. Leave a name empty to use the default."
      )
    ) {
      ForEach(Array(devices.enumerated()), id: \.element.uid) { index, d in
        let hidden = prefs.hiddenDevices.contains(d.uid)
        VStack(spacing: 0) {
          HStack(spacing: 12) {
            Image(systemName: DevicePresentation.symbol(for: d))
              .font(.system(size: 12, weight: .semibold))
              .foregroundStyle(.white)
              .frame(width: Tokens.Size.deviceCircle, height: Tokens.Size.deviceCircle)
              .background(Tokens.Color.deviceCircle, in: Circle())
              .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
              TextField(
                "",
                text: Binding(
                  get: { prefs.deviceShortNames[d.uid] ?? "" },
                  set: { prefs.deviceShortNames[d.uid] = $0.isEmpty ? nil : $0 }),
                prompt: Text(DevicePresentation.defaultShortName(d.name)).foregroundColor(Tokens.Color.tertiary)
              )
              .textFieldStyle(.plain)
              .font(.system(size: 14, weight: .medium))
              .foregroundStyle(.white)
              .accessibilityLabel(String(localized: "Short name for \(d.name)"))
              Text(d.name).font(.system(size: 12)).foregroundStyle(Tokens.Color.tertiary)
            }
            Spacer(minLength: 8)
            reorder(devices, index: index, name: d.name)
            Toggle(
              "",
              isOn: Binding(
                get: { !hidden },
                set: { show in
                  if show { prefs.hiddenDevices.remove(d.uid) } else { prefs.hiddenDevices.insert(d.uid) }
                })
            )
            .toggleStyle(.switch).labelsHidden()
            .accessibilityLabel(String(localized: "Show \(d.name)"))
          }
          .padding(.horizontal, 14)
          .padding(.vertical, 10)
          .opacity(hidden ? 0.55 : 1)
          if index < devices.count - 1 { Divider().overlay(Color.white.opacity(0.06)).padding(.leading, 52) }
        }
      }
    }
  }

  private func reorder(_ devices: [AudioDevice], index: Int, name: String) -> some View {
    HStack(spacing: 2) {
      arrow("chevron.up", enabled: index > 0, label: String(localized: "Move \(name) up")) {
        move(devices, from: index, by: -1)
      }
      arrow("chevron.down", enabled: index < devices.count - 1, label: String(localized: "Move \(name) down")) {
        move(devices, from: index, by: 1)
      }
    }
  }

  private func arrow(_ symbol: String, enabled: Bool, label: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 10, weight: .bold))
        .foregroundStyle(.white.opacity(enabled ? 0.9 : 0.25))
        .frame(width: 26, height: 26)
        .background(Tokens.Color.control, in: Circle())
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .disabled(!enabled)
    .accessibilityLabel(label)
  }

  private func move(_ devices: [AudioDevice], from index: Int, by delta: Int) {
    var uids = devices.map(\.uid)
    let to = index + delta
    guard uids.indices.contains(to) else { return }
    uids.swapAt(index, to)
    prefs.deviceOrder = uids
  }
}

// MARK: - Permissions

struct PermissionsSettings: View {
  @State private var asked = false

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      SettingsGroup(title: String(localized: "System Audio Recording")) {
        VStack(alignment: .leading, spacing: 10) {
          HStack(spacing: 10) {
            Image(systemName: "waveform")
              .font(.system(size: 14, weight: .semibold))
              .foregroundStyle(.white)
              .frame(width: 30, height: 30)
              .background(Tokens.Color.selection, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
              .accessibilityHidden(true)
            Text(String(localized: "Needed to change an app's volume or output"))
              .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
          }
          Text(
            String(
              localized:
                "Shush takes the sound of an app you change and plays it again itself, at your volume, on your output. Nothing is recorded or saved, and nothing leaves your Mac."
            )
          )
          .font(.system(size: 13)).foregroundStyle(Tokens.Color.secondary)
          Text(
            String(
              localized:
                "While Shush controls an app, macOS may show its recording indicator. Apps you haven't changed are never touched."
            )
          )
          .font(.system(size: 13)).foregroundStyle(Tokens.Color.tertiary)
          HStack(spacing: 8) {
            PillButton(
              title: asked ? String(localized: "Asked. Check the macOS prompt") : String(localized: "Ask for access"),
              prominent: !asked
            ) {
              AudioPermission.request()
              asked = true
            }
            PillButton(title: String(localized: "Open System Settings")) {
              NSWorkspace.shared.open(Links.audioCaptureSettings)
            }
          }
          .padding(.top, 2)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(14)
      }
      SettingsGroup(
        title: String(localized: "Notifications"),
        footnote: String(
          localized: "Shush shows a short notification when it moves an app, for example when headphones disconnect.")
      ) {
        SettingsRow(title: String(localized: "Notification settings"), divider: false) {
          PillButton(title: String(localized: "Open")) {
            NSWorkspace.shared.open(Links.notificationSettings)
          }
        }
      }
    }
  }
}

// MARK: - About

struct AboutSettings: View {
  private var version: String {
    let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    return "\(v) (\(b))"
  }

  var body: some View {
    VStack(spacing: 10) {
      Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96).accessibilityHidden(true)
      (Text("shush").foregroundColor(.white) + Text(".").foregroundColor(Color(hex: 0xFF6B5E)))
        .font(.system(size: 34, weight: .heavy)).tracking(-1.4)
        .accessibilityLabel("Shush")
      Text(String(localized: "Tell any app to hush.")).foregroundStyle(Tokens.Color.secondary)
      Text(String(localized: "Version \(version)")).font(.system(size: 12)).foregroundStyle(Tokens.Color.tertiary)
      HStack(spacing: 8) {
        PillButton(title: String(localized: "Website")) { NSWorkspace.shared.open(Links.site) }
        PillButton(title: String(localized: "Source code")) { NSWorkspace.shared.open(Links.repo) }
        PillButton(title: String(localized: "Report a problem")) { NSWorkspace.shared.open(Links.issues) }
      }
      .padding(.top, 6)
      PillButton(title: String(localized: "Support Ukraine: United24")) { NSWorkspace.shared.open(Links.united24) }
      Text(String(localized: "Free and open source under the MIT licence. No account, no analytics."))
        .font(.system(size: 12)).foregroundStyle(Tokens.Color.tertiary)
        .padding(.top, 4)
    }
    .frame(maxWidth: .infinity)
    .padding(.top, 18)
  }
}

// MARK: - Panel

/// Settings in a glass panel centred on the pointer's screen. Esc or a click elsewhere closes it;
/// its views are released while hidden.
final class SettingsWindowController: NSObject, NSWindowDelegate {
  private let state: AppState
  private let updater: Updater
  private let nav = SettingsNav()
  private var panel: KeyPanel?
  private var monitor: Any?

  init(state: AppState, updater: Updater) {
    self.state = state
    self.updater = updater
  }

  var isVisible: Bool { panel?.isVisible == true }

  func show(_ tab: SettingsTab? = nil) {
    if let tab { nav.tab = tab }
    let panel = self.panel ?? makePanel()
    self.panel = panel
    panel.contentView = NSHostingView(
      rootView: SettingsView(nav: nav, state: state, updater: updater) { [weak self] in self?.hide() })
    let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
    if let f = screen?.visibleFrame {
      let m = PanelShadow.margin
      let w = SettingsView.size.width + 2 * m
      let h = SettingsView.size.height + 2 * m
      panel.setFrame(NSRect(x: f.midX - w / 2, y: f.midY - h / 2 + f.height * 0.05, width: w, height: h), display: true)
    }
    // Text fields and the shortcut recorder need a key window, and the app active to receive typing.
    NSApp.activate()
    panel.makeKeyAndOrderFront(nil)
    installMonitor()
  }

  func hide() {
    guard let panel, panel.isVisible else { return }
    panel.orderOut(nil)
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
    DispatchQueue.main.async { [weak self] in
      guard let self, self.panel?.isVisible == false else { return }
      self.panel?.contentView = nil
    }
  }

  func windowDidResignKey(_ notification: Notification) {
    // The macOS permission prompt and System Settings take focus; closing then is expected.
    hide()
  }

  private func makePanel() -> KeyPanel {
    let p = KeyPanel.make(width: SettingsView.size.width)
    p.level = .floating
    p.delegate = self
    p.setAccessibilityLabel(String(localized: "Shush settings"))
    return p
  }

  private func installMonitor() {
    guard monitor == nil else { return }
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
      guard let self, e.window === self.panel else { return e }
      let flags = e.modifierFlags.intersection([.command, .option, .control, .shift])
      if Int(e.keyCode) == kVK_Escape {
        // Esc first ends a shortcut recording or text edit; only an idle panel closes.
        if let responder = self.panel?.firstResponder, responder is NSText { return e }
        self.hide()
        return nil
      }
      if flags == .command {
        if Int(e.keyCode) == kVK_ANSI_W {
          self.hide()
          return nil
        }
        let tabs = SettingsTab.allCases
        if let n = Int(e.charactersIgnoringModifiers ?? ""), (1...tabs.count).contains(n) {
          self.nav.tab = tabs[n - 1]
          return nil
        }
      }
      return e
    }
  }
}
