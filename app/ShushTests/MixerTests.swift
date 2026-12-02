import Foundation
import Testing

@testable import ShushTests

@Suite struct MixerTests {
  let group = AppGroup(id: "music", name: "Music", bundlePath: nil, processObjects: [4, 9], isPlaying: true)

  @Test func untouchedAppsAreNeverTapped() {
    let plan = Mixer.plan(
      groups: [group], prefs: [:], available: ["spk"], defaultUID: "spk", active: ["music"])
    #expect(plan.isEmpty)
  }

  @Test func changedAppIsTappedOnDefault() {
    let plan = Mixer.plan(
      groups: [group], prefs: ["music": AppPref(volume: 0.3)], available: ["spk"], defaultUID: "spk",
      active: ["music"])
    #expect(plan["music"] == Mixer.TapPlan(processObjects: [4, 9], deviceUID: "spk", gain: 0.3))
  }

  @Test func inactiveAppsAreNotTapped() {
    let plan = Mixer.plan(
      groups: [group], prefs: ["music": AppPref(volume: 0.3)], available: ["spk"], defaultUID: "spk", active: [])
    #expect(plan.isEmpty)
  }

  @Test func mutedGainIsZero() {
    #expect(AppPref(volume: 0.8, muted: true).gain == 0)
    #expect(AppPref(volume: 0.8).gain == 0.8)
  }

  @Test func missingDeviceFallsBackToDefault() {
    let pref = AppPref(deviceUID: "airpods")
    #expect(
      Mixer.route(for: pref, available: ["spk"], defaultUID: "spk") == Mixer.Route(deviceUID: "spk", fellBack: true))
    #expect(
      Mixer.route(for: pref, available: ["spk", "airpods"], defaultUID: "spk")
        == Mixer.Route(deviceUID: "airpods", fellBack: false))
    #expect(Mixer.route(for: pref, available: [], defaultUID: nil) == nil)
  }

  @Test func rebuildOnlyWhenRouteOrProcessesChange() {
    let a = Mixer.TapPlan(processObjects: [1], deviceUID: "x", gain: 0.5)
    #expect(!Mixer.needsRebuild(current: a, wanted: .init(processObjects: [1], deviceUID: "x", gain: 0.2)))
    #expect(Mixer.needsRebuild(current: a, wanted: .init(processObjects: [1, 2], deviceUID: "x", gain: 0.5)))
    #expect(Mixer.needsRebuild(current: a, wanted: .init(processObjects: [1], deviceUID: "y", gain: 0.5)))
  }

  @Test func stepClampsAndSnaps() {
    #expect(Mixer.step(0.98, by: 0.05) == 1)
    #expect(Mixer.step(0.03, by: -0.05) == 0)
    #expect(Mixer.step(0.3, by: 0.05) == 0.35)
  }

  @Test func soloMutesOthersAndRemembersThem() {
    let prefs = ["b": AppPref(volume: 0.5), "a": AppPref(muted: true)]
    let r = Mixer.solo("a", among: ["a", "b", "c"], prefs: prefs)
    #expect(r.apply["a"]?.muted == false)
    #expect(r.apply["b"] == AppPref(volume: 0.5, muted: true))
    #expect(r.apply["c"]?.muted == true)
    #expect(r.undo["b"] == AppPref(volume: 0.5))
    #expect(r.undo["c"] == AppPref())
  }

  @Test func rowOrderAndFilters() {
    let t = Date(timeIntervalSince1970: 100)
    func row(_ id: String, playing: Bool, at: Double, muted: Bool = false, device: String = "spk") -> MixerRow {
      MixerRow(
        id: id, name: id.capitalized, bundlePath: nil, isPlaying: playing, pref: AppPref(muted: muted),
        deviceUID: device, fellBack: false, lastActive: t.addingTimeInterval(at))
    }
    let rows = MixerRow.ordered([
      row("zoom", playing: false, at: 5), row("music", playing: true, at: 1), row("slack", playing: false, at: 9),
    ])
    #expect(rows.map(\.id) == ["music", "slack", "zoom"])
    #expect(row("a", playing: false, at: 0, muted: true).matches(.muted))
    #expect(!row("a", playing: false, at: 0).matches(.playing))
    #expect(row("a", playing: false, at: 0, device: "air").matches(.device("air")))
    #expect(row("music", playing: false, at: 0).matches("MUS"))
  }
}
