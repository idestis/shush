import Foundation

/// The rules that turn "what the user wants" into "which taps should exist" (SPEC §4, §5.2).
nonisolated enum Mixer {
  struct Route: Hashable, Sendable {
    let deviceUID: String
    /// The remembered device is gone, so the app plays on the default output for now.
    let fellBack: Bool
  }

  /// A tap that should exist: these processes, played on this device at this gain.
  struct TapPlan: Hashable, Sendable {
    let processObjects: [UInt32]
    let deviceUID: String
    let gain: Float
  }

  /// Remembered device if it's connected, else the default output.
  static func route(for pref: AppPref, available: Set<String>, defaultUID: String?) -> Route? {
    if let uid = pref.deviceUID, available.contains(uid) { return Route(deviceUID: uid, fellBack: false) }
    guard let def = defaultUID else { return nil }
    return Route(deviceUID: def, fellBack: pref.deviceUID != nil)
  }

  /// Taps for apps the user changed that are active now. Untouched apps are never tapped.
  static func plan(
    groups: [AppGroup], prefs: [String: AppPref], available: Set<String>, defaultUID: String?, active: Set<String>
  ) -> [String: TapPlan] {
    var out: [String: TapPlan] = [:]
    for g in groups where active.contains(g.id) && !g.processObjects.isEmpty {
      guard let pref = prefs[g.id], !pref.isDefault,
        let route = route(for: pref, available: available, defaultUID: defaultUID)
      else { continue }
      out[g.id] = TapPlan(processObjects: g.processObjects, deviceUID: route.deviceUID, gain: pref.gain)
    }
    return out
  }

  /// A running tap can take a new gain in place; anything else needs a rebuild.
  static func needsRebuild(current: TapPlan, wanted: TapPlan) -> Bool {
    current.processObjects != wanted.processObjects || current.deviceUID != wanted.deviceUID
  }

  /// Volume step for ← →, clamped, snapped to whole percent.
  static func step(_ volume: Double, by delta: Double) -> Double {
    (max(0, min(1, volume + delta)) * 100).rounded() / 100
  }

  /// Solo: everyone else muted. Returns the prefs to apply and the previous ones for undo.
  static func solo(
    _ id: String, among ids: [String], prefs: [String: AppPref]
  ) -> (apply: [String: AppPref], undo: [String: AppPref]) {
    var apply: [String: AppPref] = [:]
    var undo: [String: AppPref] = [:]
    for other in ids {
      let old = prefs[other] ?? AppPref()
      var new = old
      new.muted = other != id
      if new != old {
        apply[other] = new
        undo[other] = old
      }
    }
    return (apply, undo)
  }
}

/// Filter chips in the overlay (SPEC §3.1).
nonisolated enum MixerFilter: Hashable, Sendable {
  case all, playing, muted
  case device(String)
}

/// The row data the views read.
nonisolated struct MixerRow: Identifiable, Hashable, Sendable {
  let id: String
  let name: String
  let bundlePath: String?
  let isPlaying: Bool
  let pref: AppPref
  /// Device the app plays on now (remembered route or default).
  let deviceUID: String?
  let fellBack: Bool
  let lastActive: Date

  var subtitle: String {
    if fellBack { return String(localized: "Remembered device not connected") }
    if isPlaying { return String(localized: "Playing") }
    return lastActive == .distantPast ? String(localized: "Silent") : String(localized: "Paused")
  }

  func matches(_ query: String) -> Bool {
    let q = query.trimmingCharacters(in: .whitespaces)
    if q.isEmpty { return true }
    return name.localizedCaseInsensitiveContains(q) || id.localizedCaseInsensitiveContains(q)
  }

  func matches(_ filter: MixerFilter) -> Bool {
    switch filter {
    case .all: true
    case .playing: isPlaying
    case .muted: pref.muted
    case .device(let uid): deviceUID == uid
    }
  }

  /// Playing first, then most recently active, then name.
  static func ordered(_ rows: [MixerRow]) -> [MixerRow] {
    rows.sorted { a, b in
      if a.isPlaying != b.isPlaying { return a.isPlaying }
      if a.lastActive != b.lastActive { return a.lastActive > b.lastActive }
      return a.name.localizedStandardCompare(b.name) == .orderedAscending
    }
  }
}
