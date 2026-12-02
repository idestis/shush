import Foundation
import Observation

/// Where the overlay opens.
nonisolated enum OverlayScreen: String, CaseIterable, Codable, Sendable {
  case mouse, main
}

/// Everything Shush remembers, in UserDefaults. Per-app settings are keyed by bundle ID (SPEC §4).
@Observable
@MainActor
final class Preferences {
  @ObservationIgnored private let defaults: UserDefaults

  private enum Key {
    static let apps = "apps.v1"
    static let shortNames = "deviceShortNames.v1"
    static let hidden = "hiddenDevices.v1"
    static let order = "deviceOrder.v1"
    static let screen = "overlayScreen"
    static let dock = "showInDock"
    static let onboarded = "onboarded"
  }

  private(set) var apps: [String: AppPref] {
    didSet { save(apps, Key.apps) }
  }
  var deviceShortNames: [String: String] {
    didSet { save(deviceShortNames, Key.shortNames) }
  }
  var hiddenDevices: Set<String> {
    didSet { save(hiddenDevices, Key.hidden) }
  }
  var deviceOrder: [String] {
    didSet { save(deviceOrder, Key.order) }
  }
  var overlayScreen: OverlayScreen {
    didSet { defaults.set(overlayScreen.rawValue, forKey: Key.screen) }
  }
  var showInDock: Bool {
    didSet { defaults.set(showInDock, forKey: Key.dock) }
  }
  var onboarded: Bool {
    didSet { defaults.set(onboarded, forKey: Key.onboarded) }
  }

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    apps = Self.load(defaults, Key.apps) ?? [:]
    deviceShortNames = Self.load(defaults, Key.shortNames) ?? [:]
    hiddenDevices = Self.load(defaults, Key.hidden) ?? []
    deviceOrder = Self.load(defaults, Key.order) ?? []
    overlayScreen = defaults.string(forKey: Key.screen).flatMap(OverlayScreen.init) ?? .mouse
    showInDock = defaults.bool(forKey: Key.dock)
    onboarded = defaults.bool(forKey: Key.onboarded)
  }

  func pref(for id: String) -> AppPref { apps[id] ?? AppPref() }

  /// Back at the defaults, an app is forgotten: nothing to re-apply, nothing to tap.
  func set(_ pref: AppPref, for id: String) {
    if pref.isDefault {
      if apps[id] != nil { apps[id] = nil }
    } else if apps[id] != pref {
      apps[id] = pref
    }
  }

  func setAll(_ changes: [String: AppPref]) {
    var next = apps
    for (id, pref) in changes { next[id] = pref.isDefault ? nil : pref }
    if next != apps { apps = next }
  }

  func forget(_ id: String) { apps[id] = nil }

  private func save<T: Encodable>(_ value: T, _ key: String) {
    do {
      defaults.set(try JSONEncoder().encode(value), forKey: key)
    } catch {
      Log.make("prefs").error("save \(key, privacy: .public): \(error.localizedDescription, privacy: .public)")
    }
  }

  private static func load<T: Decodable>(_ defaults: UserDefaults, _ key: String) -> T? {
    guard let data = defaults.data(forKey: key) else { return nil }
    do {
      return try JSONDecoder().decode(T.self, from: data)
    } catch {
      Log.make("prefs").error("load \(key, privacy: .public): \(error.localizedDescription, privacy: .public)")
      return nil
    }
  }
}
