import AppKit
import UserNotifications

/// Shows `AppState.toast` messages ("Music → AirPods Max") as short native notifications: the system
/// draws them with Shush's icon, and each one is taken away again after a couple of seconds.
/// Falls back to the glass pill (`ToastController`) when notifications aren't allowed.
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
  private let state: AppState
  private let fallback: ToastController
  private let center = UNUserNotificationCenter.current()
  private let log = Log.make("notify")
  private var allowed = false
  private static let lifetime: TimeInterval = 2.6

  init(state: AppState) {
    self.state = state
    fallback = ToastController(state: state)
    super.init()
    center.delegate = self
    fallback.isEnabled = false
    center.requestAuthorization(options: [.alert]) { [weak self] granted, error in
      if let error {
        Log.make("notify").error("authorization: \(error.localizedDescription, privacy: .public)")
      }
      DispatchQueue.main.async {
        MainActor.assumeIsolated {
          self?.allowed = granted
          self?.fallback.isEnabled = !granted
        }
      }
    }
    observe()
  }

  private func observe() {
    withObservationTracking {
      _ = state.toast
    } onChange: { [weak self] in
      DispatchQueue.main.async {
        MainActor.assumeIsolated {
          self?.post()
          self?.observe()
        }
      }
    }
  }

  private func post() {
    guard allowed, let toast = state.toast else { return }
    let content = UNMutableNotificationContent()
    content.title = toast.text
    content.interruptionLevel = .active
    let id = toast.id.uuidString
    center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil)) { error in
      if let error { Log.make("notify").error("post: \(error.localizedDescription, privacy: .public)") }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.lifetime) { [center] in
      center.removeDeliveredNotifications(withIdentifiers: [id])
    }
  }

  /// Show the banner even while one of Shush's panels has focus.
  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    [.banner]
  }
}
