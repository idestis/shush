import Foundation

/// Names, symbols and order of output devices (SPEC §5.4, tokens.json › deviceSymbols).
nonisolated enum DevicePresentation {
  /// "MacBook Pro Speakers" → "MacBook Pro", "Dmytro’s AirPods Max" → "AirPods Max".
  static func defaultShortName(_ name: String) -> String {
    var s = name.trimmingCharacters(in: .whitespaces)
    for apostrophe in ["’s ", "'s "] {
      if let r = s.range(of: apostrophe), s[r.upperBound...].contains(where: \.isLetter) {
        s = String(s[r.upperBound...])
        break
      }
    }
    for suffix in [" Speakers", " Speaker"] where s.hasSuffix(suffix) && s.count > suffix.count {
      s = String(s.dropLast(suffix.count))
    }
    return s.isEmpty ? name : s
  }

  static func shortName(_ device: AudioDevice, overrides: [String: String]) -> String {
    if let custom = overrides[device.uid]?.trimmingCharacters(in: .whitespaces), !custom.isEmpty { return custom }
    return defaultShortName(device.name)
  }

  /// SF Symbol for a device, by model name first, then transport.
  static func symbol(for device: AudioDevice) -> String {
    let name = device.name.lowercased()
    if name.contains("airpods max") { return "airpodsmax" }
    if name.contains("airpods pro") { return "airpods.pro" }
    if name.contains("airpods") { return "airpods" }
    if name.contains("homepod") { return "homepod" }
    if name.contains("display") || name.contains("monitor") { return "display" }
    switch device.transport {
    case .builtIn: return "laptopcomputer"
    case .hdmi, .displayPort: return "display"
    case .bluetooth: return "headphones"
    case .airPlay: return "airplayaudio"
    case .usb, .thunderbolt: return "hifispeaker"
    case .virtual, .aggregate, .other: return "speaker.wave.2"
    }
  }

  /// Visible devices in the user's order (defines ⌥1…⌥9); new devices go last, in system order.
  static func ordered(_ devices: [AudioDevice], order: [String], hidden: Set<String>) -> [AudioDevice] {
    let visible = devices.filter { !hidden.contains($0.uid) }
    let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
    return visible.enumerated().sorted { a, b in
      let ra = rank[a.element.uid] ?? Int.max
      let rb = rank[b.element.uid] ?? Int.max
      return ra != rb ? ra < rb : a.offset < b.offset
    }.map(\.element)
  }
}
