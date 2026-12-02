import Foundation

/// An output device as Shush shows it. Pure value; Core Audio specifics stay in `Audio/`.
nonisolated struct AudioDevice: Identifiable, Hashable, Sendable {
  enum Transport: Hashable, Sendable {
    case builtIn, usb, bluetooth, airPlay, hdmi, displayPort, thunderbolt, virtual, aggregate, other
  }

  var id: String { uid }
  let objectID: UInt32
  let uid: String
  let name: String
  let transport: Transport
}

/// One Core Audio process object (a process that has an audio client).
nonisolated struct AudioProcess: Hashable, Sendable {
  let objectID: UInt32
  let pid: Int32
  let bundleID: String?
  /// Executable path from `proc_pidpath`, used to find the app bundle a helper lives in.
  let path: String?
  let isRunningOutput: Bool
}

/// A regular app from `NSWorkspace.runningApplications`.
nonisolated struct RunningApp: Hashable, Sendable {
  let pid: Int32
  let bundleID: String?
  /// Path of the `.app` bundle.
  let bundlePath: String?
  let name: String
}

/// One row: an app and every process object that plays audio for it.
nonisolated struct AppGroup: Identifiable, Hashable, Sendable {
  /// Bundle ID of the app (or a stable key for groups without one).
  let id: String
  let name: String
  let bundlePath: String?
  var processObjects: [UInt32]
  var isPlaying: Bool
}

/// What the user chose for one app. Keyed by bundle ID in `Preferences`.
nonisolated struct AppPref: Codable, Hashable, Sendable {
  var volume: Double = 1
  var muted = false
  /// nil = follow the system default output.
  var deviceUID: String?

  /// Untouched apps are never tapped (zero overhead).
  var isDefault: Bool { volume >= 0.999 && !muted && deviceUID == nil }

  /// Gain applied in the render callback.
  var gain: Float { muted ? 0 : Float(max(0, min(1, volume))) }
}
