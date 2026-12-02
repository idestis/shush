import AppKit
import CoreAudio
import ServiceManagement
import Sparkle

/// Open at login through SMAppService; the system owns the truth.
enum LoginItem {
  static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

  static func set(_ on: Bool) {
    do {
      if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    } catch {
      Log.make("login").error("login item: \(error.localizedDescription, privacy: .public)")
    }
  }
}

/// Sparkle, the only code that touches the network. Off when the build has no public key.
final class Updater {
  private let controller: SPUStandardUpdaterController?

  init() {
    let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? ""
    controller =
      key.isEmpty
      ? nil : SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
  }

  var isAvailable: Bool { controller != nil }

  var checksAutomatically: Bool {
    get { controller?.updater.automaticallyChecksForUpdates ?? false }
    set { controller?.updater.automaticallyChecksForUpdates = newValue }
  }

  func checkForUpdates() {
    NSApp.activate()
    controller?.checkForUpdates(nil)
  }
}

/// System Audio Recording has no public status API. Asking means briefly reading a tap: a global tap
/// that leaves every app unmuted, played at zero gain, so nothing changes for the user while macOS
/// shows its prompt.
enum AudioPermission {
  static func request() {
    let log = Log.make("permission")
    guard
      let output =
        (try? CA.get(CA.system, CA.address(kAudioHardwarePropertyDefaultOutputDevice), as: AudioObjectID.self)),
      let uid = try? CA.uid(of: output)
    else {
      log.error("no default output to ask with")
      return
    }
    do {
      let session = try AppAudioController(probeOn: uid)
      session.gain = 0
      DispatchQueue.main.asyncAfter(deadline: .now() + 1) { session.stop() }
    } catch {
      log.error("permission probe: \(error.localizedDescription, privacy: .public)")
    }
  }
}
