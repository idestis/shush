import Foundation
import Observation

/// A short message in a glass pill ("Music → AirPods Max"). Auto-hides after 2.2 s.
nonisolated struct Toast: Identifiable, Hashable, Sendable {
  let id = UUID()
  let text: String
}

/// Single source of truth for the UI (SPEC §5). Reads devices and processes through `AudioSystem`,
/// keeps per-app choices in `Preferences`, and owns one `TapSession` per app it controls.
/// Foundation only, so unit tests run it against fakes.
@Observable
@MainActor
final class AppState {
  let prefs: Preferences
  @ObservationIgnored private let audio: any AudioSystem
  @ObservationIgnored private let taps: any TapFactory
  @ObservationIgnored private let ownBundleID: String?
  @ObservationIgnored private let now: () -> Date
  @ObservationIgnored private let log = Log.make("state")

  /// After an app stops playing, its tap stays this long so a pause/resume doesn't leak a burst
  /// at full volume while the tap is rebuilt.
  @ObservationIgnored var grace: TimeInterval = 30

  private(set) var allDevices: [AudioDevice] = []
  private(set) var rows: [MixerRow] = []
  private(set) var defaultOutputUID: String?
  private(set) var systemOutputUID: String?
  private(set) var masterVolume: Double?
  /// Apps whose tap could not be created, with the reason.
  private(set) var tapErrors: [String: String] = [:]
  private(set) var toast: Toast?
  /// Undo for the last solo, kept until the overlay closes.
  private(set) var canUndo = false

  @ObservationIgnored private var groups: [AppGroup] = []
  @ObservationIgnored private var sessions: [String: (plan: Mixer.TapPlan, session: any TapSession)] = [:]
  @ObservationIgnored private var failed: [String: Mixer.TapPlan] = [:]
  @ObservationIgnored private var lastPlayed: [String: Date] = [:]
  @ObservationIgnored private var undoPrefs: [String: AppPref]?
  @ObservationIgnored private var graceTask: Task<Void, Never>?
  @ObservationIgnored private var toastTask: Task<Void, Never>?

  init(
    audio: any AudioSystem, taps: any TapFactory, prefs: Preferences,
    ownBundleID: String? = Bundle.main.bundleIdentifier,
    now: @escaping () -> Date = Date.init
  ) {
    self.audio = audio
    self.taps = taps
    self.prefs = prefs
    self.ownBundleID = ownBundleID
    self.now = now
  }

  // MARK: - Lifecycle

  func start() {
    audio.startObserving { [weak self] in self?.refresh() }
    refresh()
  }

  /// Quit: every tap and aggregate device goes away.
  func stop() {
    audio.stopObserving()
    graceTask?.cancel()
    for (_, s) in sessions { s.session.stop() }
    sessions = [:]
  }

  // MARK: - Devices

  /// Visible devices in the user's order; index N is ⌥(N+1).
  var devices: [AudioDevice] {
    DevicePresentation.ordered(allDevices, order: prefs.deviceOrder, hidden: prefs.hiddenDevices)
  }

  func device(_ uid: String?) -> AudioDevice? { uid.flatMap { u in allDevices.first { $0.uid == u } } }

  func shortName(_ uid: String?) -> String {
    guard let d = device(uid) else { return String(localized: "No output") }
    return DevicePresentation.shortName(d, overrides: prefs.deviceShortNames)
  }

  func symbol(_ uid: String?) -> String {
    device(uid).map(DevicePresentation.symbol) ?? "speaker.slash"
  }

  // MARK: - Refresh and reconcile

  /// Re-reads everything. Called on every Core Audio change notification and after each action.
  func refresh() {
    let before = Set(allDevices.map(\.uid))
    let beforeNames = Dictionary(allDevices.map { ($0.uid, $0) }, uniquingKeysWith: { a, _ in a })
    allDevices = audio.outputDevices()
    defaultOutputUID = audio.defaultOutputUID()
    systemOutputUID = audio.systemOutputUID()
    masterVolume = defaultOutputUID.flatMap { audio.volume(ofDevice: $0) }

    groups = AppGrouping.group(audio.processes(), apps: audio.runningApps(), ownBundleID: ownBundleID)
    let t = now()
    for g in groups where g.isPlaying { lastPlayed[g.id] = t }

    if !before.isEmpty { announceDeviceChanges(before: before, names: beforeNames) }
    rebuildRows()
    reconcile()
  }

  private func rebuildRows() {
    let available = Set(allDevices.map(\.uid))
    // Every app with an audio client is a process object, most of them silent forever (Siri,
    // QuickLook, menu bar utilities). Only list apps that play, played since launch, or were changed.
    let list = groups.filter { g in
      g.isPlaying || lastPlayed[g.id] != nil || prefs.apps[g.id] != nil
    }.map { g -> MixerRow in
      let pref = prefs.pref(for: g.id)
      let route = Mixer.route(for: pref, available: available, defaultUID: defaultOutputUID)
      return MixerRow(
        id: g.id, name: g.name, bundlePath: g.bundlePath, isPlaying: g.isPlaying, pref: pref,
        deviceUID: route?.deviceUID, fellBack: route?.fellBack ?? false, lastActive: lastPlayed[g.id] ?? .distantPast)
    }
    let ordered = MixerRow.ordered(list)
    if ordered != rows { rows = ordered }
  }

  /// Makes the running taps match the plan: stop what's no longer wanted, rebuild what moved,
  /// retune gain in place, create what's missing.
  private func reconcile() {
    let t = now()
    let active = Set(
      groups.filter { g in
        g.isPlaying || prefs.pref(for: g.id).muted
          || (lastPlayed[g.id].map { t.timeIntervalSince($0) < grace } ?? false)
      }.map(\.id))
    let plan = Mixer.plan(
      groups: groups, prefs: prefs.apps, available: Set(allDevices.map(\.uid)), defaultUID: defaultOutputUID,
      active: active)

    for (id, s) in sessions where plan[id].map({ Mixer.needsRebuild(current: s.plan, wanted: $0) }) ?? true {
      s.session.stop()
      sessions[id] = nil
    }
    for id in failed.keys where failed[id] != plan[id] { failed[id] = nil }
    var errors = tapErrors.filter { failed[$0.key] != nil }

    for (id, wanted) in plan {
      if let s = sessions[id] {
        if s.session.gain != wanted.gain { s.session.gain = wanted.gain }
        sessions[id] = (wanted, s.session)
        continue
      }
      guard failed[id] == nil else { continue }
      let name = groups.first { $0.id == id }?.name ?? id
      do {
        let session = try taps.makeTap(processObjects: wanted.processObjects, deviceUID: wanted.deviceUID, label: id)
        session.gain = wanted.gain
        sessions[id] = (wanted, session)
        errors[id] = nil
      } catch {
        failed[id] = wanted
        errors[id] = error.localizedDescription
        log.error("tap for \(id, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
        show(String(localized: "Couldn't control \(name). Check System Audio Recording in Settings."))
      }
    }
    if errors != tapErrors { tapErrors = errors }
    scheduleGraceCheck(active: active)
  }

  /// Taps kept only by the grace period need one more reconcile when it runs out. No timer otherwise.
  private func scheduleGraceCheck(active: Set<String>) {
    graceTask?.cancel()
    graceTask = nil
    let t = now()
    let expiries = sessions.keys.compactMap { id -> Date? in
      guard let g = groups.first(where: { $0.id == id }), !g.isPlaying, !prefs.pref(for: id).muted,
        let last = lastPlayed[id]
      else { return nil }
      return last.addingTimeInterval(grace)
    }
    guard let next = expiries.min() else { return }
    let delay = max(0.5, next.timeIntervalSince(t) + 0.1)
    graceTask = Task { [weak self] in
      try? await Task.sleep(for: .seconds(delay))
      guard !Task.isCancelled else { return }
      self?.reconcile()
    }
  }

  private func announceDeviceChanges(before: Set<String>, names: [String: AudioDevice]) {
    let now = Set(allDevices.map(\.uid))
    for uid in before.subtracting(now) {
      let moved = rows.filter { prefs.pref(for: $0.id).deviceUID == uid }.map(\.name)
      guard !moved.isEmpty, let gone = names[uid] else { continue }
      let name = DevicePresentation.shortName(gone, overrides: prefs.deviceShortNames)
      show(
        String(
          localized:
            "\(name) disconnected — \(moved.formatted(.list(type: .and))) moved to \(shortName(defaultOutputUID))"))
    }
    for uid in now.subtracting(before) {
      let back = rows.filter { prefs.pref(for: $0.id).deviceUID == uid }.map(\.name)
      guard !back.isEmpty else { continue }
      show(String(localized: "\(back.formatted(.list(type: .and))) back on \(shortName(uid))"))
    }
  }

  // MARK: - Actions

  func row(_ id: String) -> MixerRow? { rows.first { $0.id == id } }

  /// Any volume change unmutes, like ← → in the overlay.
  func setVolume(_ id: String, _ volume: Double) {
    var p = prefs.pref(for: id)
    p.volume = max(0, min(1, volume))
    p.muted = false
    apply(p, to: id)
  }

  func nudgeVolume(_ id: String, by delta: Double) {
    setVolume(id, Mixer.step(prefs.pref(for: id).volume, by: delta))
  }

  func toggleMute(_ id: String) {
    var p = prefs.pref(for: id)
    p.muted.toggle()
    apply(p, to: id)
  }

  /// Picking the current default output means "follow the default".
  func route(_ id: String, to uid: String) {
    var p = prefs.pref(for: id)
    p.deviceUID = uid == defaultOutputUID ? nil : uid
    apply(p, to: id)
    if let name = row(id)?.name { show("\(name) → \(shortName(uid))") }
  }

  func solo(_ id: String) {
    let change = Mixer.solo(id, among: rows.map(\.id), prefs: prefs.apps)
    guard !change.apply.isEmpty else { return }
    prefs.setAll(change.apply)
    undoPrefs = change.undo
    canUndo = true
    rebuildRows()
    reconcile()
    if let name = row(id)?.name { show(String(localized: "Only \(name) is playing")) }
  }

  func undo() {
    guard let undo = undoPrefs else { return }
    prefs.setAll(undo)
    clearUndo()
    rebuildRows()
    reconcile()
  }

  func clearUndo() {
    undoPrefs = nil
    canUndo = false
  }

  func forget(_ id: String) {
    prefs.forget(id)
    rebuildRows()
    reconcile()
  }

  func setMasterVolume(_ value: Double) {
    guard let uid = defaultOutputUID else { return }
    do {
      try audio.setVolume(value, ofDevice: uid)
      masterVolume = value
    } catch {
      log.error("master volume: \(error.localizedDescription, privacy: .public)")
    }
  }

  func setDefaultOutput(_ uid: String) {
    do { try audio.setDefaultOutput(uid) } catch {
      log.error("default output: \(error.localizedDescription, privacy: .public)")
    }
    refresh()
  }

  func setSystemOutput(_ uid: String) {
    do { try audio.setSystemOutput(uid) } catch {
      log.error("system output: \(error.localizedDescription, privacy: .public)")
    }
    refresh()
    show(String(localized: "System sounds → \(shortName(uid))"))
  }

  /// The device after `uid` in the visible order, for one-click cycling in the tray.
  func nextDevice(after uid: String?) -> String? {
    let list = devices
    guard !list.isEmpty else { return nil }
    let i = list.firstIndex { $0.uid == uid } ?? -1
    return list[(i + 1) % list.count].uid
  }

  /// Live peak for an app's meter, or nil when Shush isn't tapping it (no level available).
  func level(_ id: String) -> Float? { sessions[id]?.session.peak }

  func isControlled(_ id: String) -> Bool { sessions[id] != nil }

  func show(_ text: String) {
    toast = Toast(text: text)
    toastTask?.cancel()
    toastTask = Task { [weak self] in
      try? await Task.sleep(for: .seconds(2.2))
      guard !Task.isCancelled else { return }
      self?.toast = nil
    }
  }

  private func apply(_ p: AppPref, to id: String) {
    prefs.set(p, for: id)
    if p != AppPref(), lastPlayed[id] == nil { lastPlayed[id] = now() }
    rebuildRows()
    reconcile()
  }
}
