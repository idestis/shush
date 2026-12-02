import Foundation
import Testing

@testable import ShushTests

@MainActor
final class FakeAudio: AudioSystem {
  var devices = [
    AudioDevice(objectID: 1, uid: "spk", name: "MacBook Pro Speakers", transport: .builtIn),
    AudioDevice(objectID: 2, uid: "air", name: "AirPods Max", transport: .bluetooth),
  ]
  var procs: [AudioProcess] = []
  var apps: [RunningApp] = []
  var defaultUID: String? = "spk"
  var systemUID: String? = "spk"
  var volumes: [String: Double] = ["spk": 0.5]
  var onChange: (@MainActor () -> Void)?

  func outputDevices() -> [AudioDevice] { devices }
  func processes() -> [AudioProcess] { procs }
  func runningApps() -> [RunningApp] { apps }
  func defaultOutputUID() -> String? { defaultUID }
  func systemOutputUID() -> String? { systemUID }
  func setDefaultOutput(_ uid: String) throws { defaultUID = uid }
  func setSystemOutput(_ uid: String) throws { systemUID = uid }
  func volume(ofDevice uid: String) -> Double? { volumes[uid] }
  func setVolume(_ value: Double, ofDevice uid: String) throws { volumes[uid] = value }
  func startObserving(_ onChange: @escaping @MainActor () -> Void) { self.onChange = onChange }
  func stopObserving() { onChange = nil }

  func play(_ bundle: String, object: UInt32, pid: Int32, playing: Bool = true) {
    procs.removeAll { $0.objectID == object }
    procs.append(AudioProcess(objectID: object, pid: pid, bundleID: bundle, path: nil, isRunningOutput: playing))
    if !apps.contains(where: { $0.pid == pid }) {
      apps.append(RunningApp(pid: pid, bundleID: bundle, bundlePath: "/Applications/\(bundle).app", name: bundle))
    }
  }
}

@MainActor
final class FakeTap: TapSession {
  let processObjects: [UInt32]
  let deviceUID: String
  var gain: Float = 1
  var peak: Float = 0
  var stopped = false
  init(_ p: [UInt32], _ d: String) {
    processObjects = p
    deviceUID = d
  }
  func stop() { stopped = true }
}

@MainActor
final class FakeTaps: TapFactory {
  var made: [FakeTap] = []
  var fail = false
  var live: [FakeTap] { made.filter { !$0.stopped } }
  func makeTap(processObjects: [UInt32], deviceUID: String, label: String) throws -> any TapSession {
    if fail { throw CocoaError(.featureUnsupported) }
    let t = FakeTap(processObjects, deviceUID)
    made.append(t)
    return t
  }
}

@MainActor
@Suite struct AppStateTests {
  let audio = FakeAudio()
  let taps = FakeTaps()
  let state: AppState

  init() {
    let name = "shush.tests.\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name)!
    d.removePersistentDomain(forName: name)
    state = AppState(audio: audio, taps: taps, prefs: Preferences(defaults: d), ownBundleID: "shush")
    audio.play("Music", object: 10, pid: 100)
    audio.play("Safari", object: 20, pid: 200)
    state.start()
  }

  @Test func listsAppsAndTapsNothing() {
    #expect(Set(state.rows.map(\.id)) == ["Music", "Safari"])
    #expect(taps.made.isEmpty)
    #expect(state.masterVolume == 0.5)
  }

  @Test func volumeCreatesTapAndRetunesInPlace() {
    state.setVolume("Music", 0.3)
    #expect(taps.live.count == 1)
    #expect(taps.live[0].gain == 0.3)
    #expect(taps.live[0].deviceUID == "spk")
    state.setVolume("Music", 0.6)
    #expect(taps.made.count == 1)
    #expect(taps.live[0].gain == 0.6)
  }

  @Test func muteThenBackToDefaultRemovesTap() {
    state.toggleMute("Safari")
    #expect(taps.live.first?.gain == 0)
    state.toggleMute("Safari")
    #expect(taps.live.isEmpty)
    #expect(state.prefs.apps.isEmpty)
  }

  @Test func routingRebuildsOnNewDevice() {
    state.route("Music", to: "air")
    #expect(taps.live.map(\.deviceUID) == ["air"])
    #expect(state.toast?.text == "Music → AirPods Max")
    // Picking the default again means "follow the default": tap goes away.
    state.route("Music", to: "spk")
    #expect(taps.live.isEmpty)
  }

  @Test func disconnectFallsBackAndReconnectRestores() {
    state.route("Music", to: "air")
    let airpods = audio.devices.removeLast()
    state.refresh()
    #expect(taps.live.map(\.deviceUID) == ["spk"])
    #expect(state.row("Music")?.fellBack == true)
    #expect(state.toast?.text.contains("disconnected") == true)
    audio.devices.append(airpods)
    state.refresh()
    #expect(taps.live.map(\.deviceUID) == ["air"])
    #expect(state.row("Music")?.fellBack == false)
  }

  @Test func newHelperProcessRebuildsTap() {
    state.setVolume("Music", 0.4)
    audio.procs.append(AudioProcess(objectID: 11, pid: 100, bundleID: "Music", path: nil, isRunningOutput: true))
    state.refresh()
    #expect(taps.live.count == 1)
    #expect(taps.live[0].processObjects == [10, 11])
    #expect(taps.made.count == 2)
  }

  @Test func soloAndUndo() {
    state.solo("Music")
    #expect(state.row("Safari")?.pref.muted == true)
    #expect(state.row("Music")?.pref.muted == false)
    #expect(state.canUndo)
    state.undo()
    #expect(state.row("Safari")?.pref.muted == false)
    #expect(taps.live.isEmpty)
  }

  @Test func failedTapIsReportedOnceAndNotRetried() {
    taps.fail = true
    state.setVolume("Music", 0.2)
    #expect(state.tapErrors["Music"] != nil)
    state.refresh()
    #expect(taps.made.isEmpty)
    taps.fail = false
    state.setVolume("Music", 0.25)
    #expect(state.tapErrors["Music"] == nil)
    #expect(taps.live.count == 1)
  }

  @Test func stopTearsEverythingDown() {
    state.setVolume("Music", 0.2)
    state.toggleMute("Safari")
    state.stop()
    #expect(taps.live.isEmpty)
    #expect(audio.onChange == nil)
  }

  @Test func silentAppsAreNotListedUntilTheyPlay() {
    audio.play("Siri", object: 30, pid: 300, playing: false)
    state.refresh()
    #expect(state.row("Siri") == nil)
    audio.play("Siri", object: 30, pid: 300, playing: true)
    state.refresh()
    audio.play("Siri", object: 30, pid: 300, playing: false)
    state.refresh()
    #expect(state.row("Siri")?.subtitle == "Paused")
  }

  @Test func playingAppsComeFirst() {
    audio.play("Music", object: 10, pid: 100, playing: false)
    state.refresh()
    #expect(state.rows.first?.id == "Safari")
  }
}
