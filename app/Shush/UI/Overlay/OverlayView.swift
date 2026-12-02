import AppKit
import SwiftUI

/// Quick Mixer (SPEC §3.1, mocks/overlay.html): search, filter chips, app rows, footer.
struct OverlayView: View {
  @Bindable var model: OverlayModel
  let focusToken: Int
  let onHeight: (CGFloat) -> Void
  @FocusState private var searchFocused: Bool

  /// Rows beyond this scroll.
  private static let maxListHeight: CGFloat = 520

  var body: some View {
    VStack(spacing: 8) {
      header
      searchField
      chips
      list
      Divider().overlay(Color.white.opacity(0.12)).padding(.horizontal, 4)
      footer
    }
    .padding(Tokens.Size.panelPadding)
    .frame(width: Tokens.Size.overlayWidth)
    .glassPanel(radius: Tokens.Radius.panel)
    .environment(\.colorScheme, .dark)
    .panelShadow()
    .fixedSize(horizontal: false, vertical: true)
    .reportHeight(onHeight)
    .onAppear { searchFocused = true }
    .onChange(of: focusToken) { searchFocused = true }
  }

  // MARK: - Header

  /// Says what this is: icon and wordmark, plus settings and close.
  private var header: some View {
    HStack(spacing: 8) {
      Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 20, height: 20).accessibilityHidden(true)
      // Wordmark: coral is a brand colour, used only for the period.
      (Text("shush").foregroundColor(.white) + Text(".").foregroundColor(Color(hex: 0xFF6B5E)))
        .font(.system(size: 16, weight: .heavy))
        .tracking(-0.6)
        .accessibilityLabel("Shush")
      Text(String(localized: "Quick Mixer"))
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(Tokens.Color.secondary)
        .padding(.horizontal, 8).padding(.vertical, 2)
        .background(Tokens.Color.control, in: Capsule())
      Spacer()
      headerButton("gearshape", label: String(localized: "Settings")) { model.onSettings?() }
      headerButton("xmark", label: String(localized: "Close Quick Mixer")) { model.onClose?() }
    }
    .padding(.horizontal, 6)
    .padding(.top, 2)
  }

  private func headerButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(Tokens.Color.secondary)
        .frame(width: 24, height: 24)
        .background(Tokens.Color.control, in: Circle())
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(label)
  }

  // MARK: - Search

  private var searchField: some View {
    HStack(spacing: 12) {
      Image(systemName: "magnifyingglass")
        .font(.system(size: 19, weight: .medium))
        .foregroundStyle(Tokens.Color.secondary)
        .accessibilityHidden(true)
      TextField(String(localized: "Find an app making sound…"), text: $model.query)
        .textFieldStyle(.plain)
        .font(Tokens.Font.search)
        .foregroundStyle(.white)
        .focused($searchFocused)
        .accessibilityLabel(String(localized: "Search apps"))
      if model.playingCount > 0 {
        Text(String(localized: "\(model.playingCount) playing"))
          .font(Tokens.Font.control)
          .foregroundStyle(Tokens.Color.playing)
          .padding(.horizontal, 10).padding(.vertical, 5)
          .background(Tokens.Color.playing.opacity(0.16), in: Capsule())
      }
    }
    .padding(.horizontal, 16)
    .frame(height: 56)
    .background(
      Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: Tokens.Radius.searchField, style: .continuous))
  }

  // MARK: - Chips

  private var chips: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 6) {
        ForEach(model.chips) { chip in
          let on = chip.filter == model.filter
          Button {
            model.setFilter(chip.filter)
          } label: {
            HStack(spacing: 6) {
              Image(systemName: chip.symbol).font(.system(size: 12, weight: .semibold))
              Text(chip.label)
              Text("\(chip.count)").foregroundStyle(
                on ? Tokens.Color.segmentSelectedText.opacity(0.55) : Tokens.Color.tertiary)
            }
            .font(Tokens.Font.chip)
            .foregroundStyle(on ? Tokens.Color.segmentSelectedText : .white)
            .padding(.horizontal, 12)
            .frame(height: Tokens.Size.chipHeight)
            .background(on ? Tokens.Color.segmentSelected : Tokens.Color.control, in: Capsule())
            .contentShape(Capsule())
          }
          .buttonStyle(.plain)
          .accessibilityLabel("\(chip.label), \(chip.count)")
          .accessibilityAddTraits(on ? .isSelected : [])
        }
      }
      .padding(.horizontal, 2)
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(String(localized: "Filters"))
  }

  // MARK: - List

  @ViewBuilder
  private var list: some View {
    let rows = model.visibleRows
    if rows.isEmpty {
      VStack(spacing: 6) {
        Image(systemName: "speaker.zzz").font(.system(size: 26)).foregroundStyle(Tokens.Color.tertiary)
        Text(model.state.rows.isEmpty ? String(localized: "No apps are making sound") : String(localized: "No matches"))
          .font(Tokens.Font.rowTitle).foregroundStyle(Tokens.Color.secondary)
        Text(String(localized: "Apps show up here once they play audio."))
          .font(Tokens.Font.rowSubtitle).foregroundStyle(Tokens.Color.tertiary)
      }
      .frame(maxWidth: .infinity)
      .padding(.vertical, 28)
    } else {
      ScrollViewReader { proxy in
        ScrollView(.vertical, showsIndicators: false) {
          VStack(spacing: 2) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
              OverlayRow(model: model, row: row, selected: index == model.nav.selection)
                .id(row.id)
            }
          }
          .reportHeight { listHeight = $0 }
        }
        .frame(height: min(listHeight, Self.maxListHeight))
        .onChange(of: model.nav.selection) {
          if let id = model.selected?.id { withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(id) } }
        }
      }
    }
  }

  @State private var listHeight: CGFloat = Tokens.Size.rowHeight

  // MARK: - Footer

  private var footer: some View {
    HStack(spacing: 14) {
      KeyHint(keys: "↑↓", label: String(localized: "select"))
      KeyHint(keys: "←→", label: String(localized: "volume"))
      KeyHint(keys: "⌥M", label: String(localized: "mute"))
      KeyHint(keys: "⌥D", label: String(localized: "output"))
      KeyHint(keys: "esc", label: String(localized: "close"))
      Spacer(minLength: 8)
      Button {
        if let next = model.state.nextDevice(after: model.state.systemOutputUID) { model.state.setSystemOutput(next) }
      } label: {
        HStack(spacing: 4) {
          Text(String(localized: "System sounds")).foregroundStyle(Tokens.Color.secondary)
          Image(systemName: "arrow.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(
            Tokens.Color.secondary)
          Text(model.state.shortName(model.state.systemOutputUID)).fontWeight(.semibold)
        }
        .font(Tokens.Font.footer)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(
        String(localized: "System sounds play on \(model.state.shortName(model.state.systemOutputUID)). Change output"))
    }
    .padding(.horizontal, 12)
    .padding(.top, 2)
    .padding(.bottom, 6)
  }
}

/// One app row. Collapsed: icon, name, meter, output, %, mute. Selected: lighter fill, picker, volume.
struct OverlayRow: View {
  let model: OverlayModel
  let row: MixerRow
  let selected: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var state: AppState { model.state }
  private var expanded: Bool { selected && model.nav.expanded }
  private var pickerOpen: Bool { selected && model.nav.pickerOpen }

  var body: some View {
    VStack(spacing: 10) {
      HStack(spacing: 12) {
        AppIcon(name: row.name, bundlePath: row.bundlePath)
          .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.appIcon, style: .continuous))
        VStack(alignment: .leading, spacing: 1) {
          Text(row.name).font(Tokens.Font.rowTitle).foregroundStyle(.white).lineLimit(1)
          Text(subtitle).font(Tokens.Font.rowSubtitle).foregroundStyle(subtitleColor).lineLimit(1)
        }
        Spacer(minLength: 8)
        LevelMeter(active: row.isPlaying && !row.pref.muted) { [state, id = row.id] in state.level(id) }
        DeviceButton(
          symbol: state.symbol(row.deviceUID), name: state.shortName(row.deviceUID), open: pickerOpen,
          accessibilityLabel: String(
            localized: "Output: \(state.device(row.deviceUID)?.name ?? state.shortName(row.deviceUID)). Change output")
        ) {
          model.togglePicker(row.id)
        }
        Text(row.pref.muted ? String(localized: "Muted") : row.pref.volume.percent)
          .font(.system(size: 14, weight: .semibold).monospacedDigit())
          .foregroundStyle(Tokens.Color.secondary)
          .frame(width: 52, alignment: .trailing)
          .accessibilityHidden(true)
        MuteButton(muted: row.pref.muted, appName: row.name) { state.toggleMute(row.id) }
      }
      .frame(height: Tokens.Size.rowHeight - 16)

      if pickerOpen { OutputPicker(model: model, row: row).transition(reveal) }
      if expanded { volumeRow.transition(reveal) }
    }
    .padding(8)
    .background(
      selected ? Tokens.Color.rowSelected : .clear,
      in: RoundedRectangle(cornerRadius: Tokens.Radius.row, style: .continuous)
    )
    .opacity(row.pref.muted ? 0.62 : 1)
    .contentShape(Rectangle())
    .onTapGesture { model.select(row.id) }
    .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: pickerOpen)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: expanded)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(row.name)
  }

  private var subtitle: String {
    if let error = state.tapErrors[row.id] { return error }
    return row.subtitle
  }

  private var subtitleColor: Color {
    state.tapErrors[row.id] != nil || row.fellBack ? Color.yellow.opacity(0.85) : Tokens.Color.secondary
  }

  /// Picker and volume slide down from the row and fade; instant with Reduce Motion.
  private var reveal: AnyTransition {
    reduceMotion
      ? .identity
      : .asymmetric(
        insertion: .opacity.combined(with: .offset(y: -8)).combined(with: .scale(scale: 0.97, anchor: .top)),
        removal: .opacity.combined(with: .offset(y: -6)))
  }

  private var volumeRow: some View {
    HStack(spacing: 14) {
      Text(String(localized: "Volume")).font(.system(size: 13, weight: .medium)).foregroundStyle(Tokens.Color.secondary)
      VolumeSlider(
        value: Binding(get: { row.pref.volume }, set: { state.setVolume(row.id, $0) }),
        label: String(localized: "\(row.name) volume"), dimmed: row.pref.muted)
      Button {
        state.solo(row.id)
      } label: {
        HStack(spacing: 4) {
          Text(String(localized: "Solo"))
          Text("⌥S").foregroundStyle(Tokens.Color.tertiary)
        }
        .font(Tokens.Font.control)
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(Tokens.Color.control, in: RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous))
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(String(localized: "Solo \(row.name)"))
      .accessibilityHint(String(localized: "Mutes every other app"))
    }
    // Same inset as the segments inside the picker track, so the edges line up.
    .padding(.horizontal, 12)
    .padding(.bottom, 2)
  }
}

/// Full-width segmented control, one segment per output device (SPEC §3.1). A radio group for VoiceOver.
struct OutputPicker: View {
  let model: OverlayModel
  let row: MixerRow

  var body: some View {
    let state = model.state
    HStack(spacing: 4) {
      ForEach(Array(state.devices.enumerated()), id: \.element.uid) { index, device in
        let on = device.uid == row.deviceUID
        Button {
          model.route(row.id, to: device.uid)
        } label: {
          HStack(spacing: 8) {
            Image(systemName: state.symbol(device.uid))
              .font(.system(size: 11, weight: .semibold))
              .foregroundStyle(.white)
              .frame(width: Tokens.Size.deviceCircle, height: Tokens.Size.deviceCircle)
              .background(on ? Tokens.Color.selection : Tokens.Color.deviceCircle, in: Circle())
            Text(state.shortName(device.uid))
              .font(.system(size: 13, weight: .semibold))
              .lineLimit(1)
              .foregroundStyle(on ? Tokens.Color.segmentSelectedText : .white)
          }
          .frame(maxWidth: .infinity)
          .frame(height: Tokens.Size.segmentHeight + 4)
          .background(on ? Tokens.Color.segmentSelected : .clear, in: Capsule())
          .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(state.shortName(device.uid))
        .accessibilityHint(index < 9 ? String(localized: "Option \(index + 1)") : "")
        .accessibilityAddTraits(on ? [.isSelected] : [])
      }
    }
    .padding(4)
    .background(Tokens.Color.segmentTrack, in: Capsule())
    .accessibilityElement(children: .contain)
    .accessibilityLabel(String(localized: "Output for \(row.name)"))
  }
}
