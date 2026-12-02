import Foundation
import Observation

/// What the Quick Mixer shows and how it reacts to keys. Keys go through `MixerKeys.reduce`.
@Observable
@MainActor
final class OverlayModel {
  let state: AppState
  var nav = MixerKeys.State()
  var filter: MixerFilter = .all
  @ObservationIgnored var onClose: (() -> Void)?
  @ObservationIgnored var onSettings: (() -> Void)?

  init(state: AppState) {
    self.state = state
  }

  struct Chip: Identifiable, Hashable {
    let filter: MixerFilter
    let label: String
    let symbol: String
    let count: Int
    var id: MixerFilter { filter }
  }

  var query: String {
    get { nav.query }
    set {
      nav.query = newValue
      nav.selection = 0
      nav.pickerOpen = false
    }
  }

  var visibleRows: [MixerRow] { state.rows.filter { $0.matches(filter) && $0.matches(nav.query) } }

  var selected: MixerRow? {
    let rows = visibleRows
    guard !rows.isEmpty else { return nil }
    return rows[min(max(0, nav.selection), rows.count - 1)]
  }

  var playingCount: Int { state.rows.filter(\.isPlaying).count }

  /// All · Playing · Muted · one chip per output device that currently has apps.
  var chips: [Chip] {
    let rows = state.rows
    var chips = [
      Chip(filter: .all, label: String(localized: "All"), symbol: Tokens.Symbol.all, count: rows.count),
      Chip(
        filter: .playing, label: String(localized: "Playing"), symbol: Tokens.Symbol.playing,
        count: rows.filter(\.isPlaying).count),
      Chip(
        filter: .muted, label: String(localized: "Muted"), symbol: Tokens.Symbol.muted,
        count: rows.filter(\.pref.muted).count),
    ]
    for d in state.devices {
      let n = rows.filter { $0.deviceUID == d.uid }.count
      if n > 0 {
        chips.append(
          Chip(filter: .device(d.uid), label: state.shortName(d.uid), symbol: state.symbol(d.uid), count: n))
      }
    }
    return chips
  }

  func reset() {
    nav = MixerKeys.State()
    filter = .all
    state.clearUndo()
  }

  func setFilter(_ f: MixerFilter) {
    filter = f
    nav.selection = 0
    nav.pickerOpen = false
  }

  func select(_ id: String) {
    guard let i = visibleRows.firstIndex(where: { $0.id == id }) else { return }
    if nav.selection != i {
      nav.selection = i
      nav.pickerOpen = false
      nav.expanded = true
    }
  }

  func togglePicker(_ id: String) {
    select(id)
    _ = handle(.picker)
  }

  func route(_ id: String, to uid: String) {
    state.route(id, to: uid)
    nav.pickerOpen = false
  }

  /// Returns true when the key was used.
  @discardableResult
  func handle(_ key: MixerKeys.Key) -> Bool {
    let rows = visibleRows
    let devices = state.devices
    let command = MixerKeys.reduce(&nav, key, rows: rows.count, devices: devices.count)
    let id = rows.isEmpty ? nil : rows[min(nav.selection, rows.count - 1)].id
    switch command {
    case .none: break
    case .volume(let delta): if let id { state.nudgeVolume(id, by: delta) }
    case .toggleMute: if let id { state.toggleMute(id) }
    case .solo: if let id { state.solo(id) }
    case .route(let n): if let id { state.route(id, to: devices[n].uid) }
    case .undo:
      guard state.canUndo else { return false }
      state.undo()
    case .close: onClose?()
    }
    // Keep the selection on the same app when the order changes (playing apps move up).
    if let id, let i = visibleRows.firstIndex(where: { $0.id == id }) { nav.selection = i }
    return true
  }
}
