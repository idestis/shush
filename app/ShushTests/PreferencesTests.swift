import Foundation
import Testing

@testable import ShushTests

@MainActor
@Suite struct PreferencesTests {
  func fresh() -> UserDefaults {
    let name = "shush.tests.\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name)!
    d.removePersistentDomain(forName: name)
    return d
  }

  @Test func roundTrip() {
    let d = fresh()
    let p = Preferences(defaults: d)
    p.set(AppPref(volume: 0.3, muted: true, deviceUID: "air"), for: "com.apple.Music")
    p.deviceShortNames = ["air": "Max"]
    p.hiddenDevices = ["hdmi"]
    p.deviceOrder = ["air", "spk"]
    p.overlayScreen = .main
    let q = Preferences(defaults: d)
    #expect(q.pref(for: "com.apple.Music") == AppPref(volume: 0.3, muted: true, deviceUID: "air"))
    #expect(q.deviceShortNames == ["air": "Max"])
    #expect(q.hiddenDevices == ["hdmi"])
    #expect(q.deviceOrder == ["air", "spk"])
    #expect(q.overlayScreen == .main)
  }

  @Test func defaultPrefsAreForgotten() {
    let p = Preferences(defaults: fresh())
    p.set(AppPref(volume: 0.5), for: "a")
    #expect(p.apps["a"] != nil)
    p.set(AppPref(), for: "a")
    #expect(p.apps["a"] == nil)
  }
}
