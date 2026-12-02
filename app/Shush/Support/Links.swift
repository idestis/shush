import Foundation

/// Every URL the app can open. Opening one hands it to the browser; the app itself never fetches them.
nonisolated enum Links {
  static let repo = URL(string: "https://github.com/idestis/shush")!
  static let site = URL(string: "https://idestis.github.io/shush/")!
  static let issues = URL(string: "https://github.com/idestis/shush/issues")!
  static let united24 = URL(string: "https://u24.gov.ua/")!
  /// Privacy & Security › Screen & System Audio Recording.
  static let audioCaptureSettings = URL(
    string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture")!
  static let notificationSettings = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!
  static let soundSettings = URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")!
}
