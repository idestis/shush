import Testing

@testable import ShushTests

@Suite struct DevicePresentationTests {
  func device(_ uid: String, _ name: String, _ t: AudioDevice.Transport = .usb) -> AudioDevice {
    AudioDevice(objectID: 1, uid: uid, name: name, transport: t)
  }

  @Test(arguments: [
    ("MacBook Pro Speakers", "MacBook Pro"),
    ("Dmytro’s AirPods Max", "AirPods Max"),
    ("Kitchen's HomePod", "HomePod"),
    ("Studio Display Speakers", "Studio Display"),
    ("Speakers", "Speakers"),
    ("Scarlett 2i2", "Scarlett 2i2"),
  ])
  func shortNames(name: String, short: String) {
    #expect(DevicePresentation.defaultShortName(name) == short)
  }

  @Test func overrideWins() {
    let d = device("a", "MacBook Pro Speakers")
    #expect(DevicePresentation.shortName(d, overrides: ["a": "Laptop"]) == "Laptop")
    #expect(DevicePresentation.shortName(d, overrides: ["a": "  "]) == "MacBook Pro")
  }

  @Test func symbols() {
    #expect(DevicePresentation.symbol(for: device("a", "MacBook Pro Speakers", .builtIn)) == "laptopcomputer")
    #expect(DevicePresentation.symbol(for: device("b", "My AirPods Max", .bluetooth)) == "airpodsmax")
    #expect(DevicePresentation.symbol(for: device("c", "Bose QC", .bluetooth)) == "headphones")
    #expect(DevicePresentation.symbol(for: device("d", "Living Room", .airPlay)) == "airplayaudio")
  }

  @Test func orderAndHidden() {
    let all = [device("a", "A"), device("b", "B"), device("c", "C"), device("d", "D")]
    let out = DevicePresentation.ordered(all, order: ["c", "a"], hidden: ["b"])
    #expect(out.map(\.uid) == ["c", "a", "d"])
  }
}
