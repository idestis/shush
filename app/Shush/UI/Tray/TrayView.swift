import KeyboardShortcuts
import SwiftUI

/// The tray popover (SPEC §3.2, mocks/tray.html): output + master volume, apps playing,
/// system sounds, footer.
struct TrayView: View {
  let state: AppState
  let openMixer: () -> Void
  let openSettings: () -> Void
  let onHeight: (CGFloat) -> Void

  /// Playing apps, plus any the user has changed (a muted app is quiet but still belongs here).
  private var rows: [MixerRow] { state.rows.filter { $0.isPlaying || !$0.pref.isDefault } }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      outputCard
      Text(String(localized: "Apps playing").uppercased())
        .font(.system(size: 11, weight: .semibold))
        .tracking(0.6)
        .foregroundStyle(Tokens.Color.secondary)
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .accessibilityAddTraits(.isHeader)
      if rows.isEmpty {
        Text(String(localized: "Nothing is playing right now."))
          .font(Tokens.Font.rowSubtitle)
          .foregroundStyle(Tokens.Color.tertiary)
          .padding(.horizontal, 12)
          .padding(.bottom, 4)
      } else {
        VStack(spacing: 2) {
          ForEach(rows) { TrayRow(state: state, row: $0) }
        }
      }
      systemSoundsCard
      Divider().overlay(Color.white.opacity(0.12))
      footer
    }
    .padding(Tokens.Size.panelPadding)
    .frame(width: Tokens.Size.trayWidth)
    .glassPanel(radius: Tokens.Radius.trayPanel)
    .environment(\.colorScheme, .dark)
    .panelShadow()
    .fixedSize(horizontal: false, vertical: true)
    .reportHeight(onHeight)
  }

  private var outputCard: some View {
    VStack(spacing: 12) {
      HStack {
        Text(String(localized: "Output")).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
        Spacer()
        Menu {
          ForEach(state.devices) { d in
            Button {
              state.setDefaultOutput(d.uid)
            } label: {
              if d.uid == state.defaultOutputUID {
                Label(d.name, systemImage: "checkmark")
              } else {
                Text(d.name)
              }
            }
          }
        } label: {
          HStack(spacing: 6) {
            Image(systemName: state.symbol(state.defaultOutputUID))
            Text(state.device(state.defaultOutputUID)?.name ?? String(localized: "No output")).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
          }
          .font(Tokens.Font.control)
          .foregroundStyle(.white)
          .padding(.horizontal, 11)
          .frame(height: 28)
          .background(Tokens.Color.control, in: Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(
          String(localized: "Main output: \(state.device(state.defaultOutputUID)?.name ?? ""). Change output"))
      }
      HStack(spacing: 10) {
        Image(systemName: "speaker.fill").font(.system(size: 11)).foregroundStyle(Tokens.Color.secondary)
          .accessibilityHidden(true)
        VolumeSlider(
          value: Binding(get: { state.masterVolume ?? 0 }, set: { state.setMasterVolume($0) }),
          label: String(localized: "Main volume"), dimmed: state.masterVolume == nil
        )
        .disabled(state.masterVolume == nil)
        Image(systemName: "speaker.wave.3.fill").font(.system(size: 11)).foregroundStyle(Tokens.Color.secondary)
          .accessibilityHidden(true)
      }
    }
    .padding(12)
    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
  }

  private var systemSoundsCard: some View {
    HStack(spacing: 10) {
      Image(systemName: "bell.fill")
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(.white)
        .frame(width: Tokens.Size.trayAppIcon, height: Tokens.Size.trayAppIcon)
        .background(Color(hex: 0xFF9F0A), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 1) {
        Text(String(localized: "System sounds")).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
        Text(String(localized: "Alerts & UI feedback")).font(Tokens.Font.rowSubtitle).foregroundStyle(
          Tokens.Color.secondary)
      }
      Spacer()
      DeviceBadge(
        state: state, uid: state.systemOutputUID, label: String(localized: "System sounds"),
        prominent: state.systemOutputUID != state.defaultOutputUID
      ) { uid in state.setSystemOutput(uid) }
    }
    .padding(10)
    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
  }

  private var footer: some View {
    HStack {
      Button(action: openMixer) {
        HStack(spacing: 8) {
          Text(String(localized: "Open Quick Mixer"))
          if let s = KeyboardShortcuts.getShortcut(for: .toggleQuickMixer) {
            Text(s.description).foregroundStyle(Tokens.Color.tertiary)
          }
        }
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .frame(height: 32)
        .background(Tokens.Color.control, in: RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous))
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      Spacer()
      Button(action: openSettings) {
        Image(systemName: "gearshape")
          .font(.system(size: 15, weight: .medium))
          .foregroundStyle(.white)
          .frame(width: 32, height: 32)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(String(localized: "Settings"))
    }
    .padding(.horizontal, 2)
  }
}

/// A compact tray row: icon, name, subtitle, output badge, mute; slider and % below.
struct TrayRow: View {
  let state: AppState
  let row: MixerRow

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 10) {
        AppIcon(name: row.name, bundlePath: row.bundlePath, size: Tokens.Size.trayAppIcon)
        VStack(alignment: .leading, spacing: 1) {
          Text(row.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
          Text(state.tapErrors[row.id] ?? row.subtitle).font(Tokens.Font.rowSubtitle).foregroundStyle(
            Tokens.Color.secondary
          ).lineLimit(1)
        }
        Spacer(minLength: 6)
        DeviceBadge(state: state, uid: row.deviceUID, label: row.name, prominent: row.pref.deviceUID != nil) { uid in
          state.route(row.id, to: uid)
        }
        MuteButton(muted: row.pref.muted, appName: row.name, size: 30) { state.toggleMute(row.id) }
      }
      HStack(spacing: 10) {
        VolumeSlider(
          value: Binding(get: { row.pref.volume }, set: { state.setVolume(row.id, $0) }),
          label: String(localized: "\(row.name) volume"), dimmed: row.pref.muted)
        Text(row.pref.volume.percent)
          .font(.system(size: 13, weight: .semibold).monospacedDigit())
          .foregroundStyle(Tokens.Color.secondary)
          .frame(width: 40, alignment: .trailing)
          .accessibilityHidden(true)
      }
      .padding(.leading, Tokens.Size.trayAppIcon + 10)
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .opacity(row.pref.muted ? 0.62 : 1)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(row.name)
  }
}

/// Output badge: click = next device; right-click = every device.
struct DeviceBadge: View {
  let state: AppState
  let uid: String?
  let label: String
  var prominent = false
  let choose: (String) -> Void

  var body: some View {
    DeviceButton(
      symbol: state.symbol(uid), name: state.shortName(uid), chevron: false, prominent: prominent,
      accessibilityLabel: String(localized: "\(label) output: \(state.shortName(uid)). Next output")
    ) {
      if let next = state.nextDevice(after: uid) { choose(next) }
    }
    .contextMenu {
      ForEach(state.devices) { d in
        Button {
          choose(d.uid)
        } label: {
          if d.uid == uid { Label(d.name, systemImage: "checkmark") } else { Text(d.name) }
        }
      }
    }
  }
}
