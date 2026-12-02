import Foundation

/// Everything `AppState` needs from Core Audio and the workspace. The real one is `CoreAudioSystem`;
/// tests use a fake so state logic runs without touching audio hardware.
@MainActor
protocol AudioSystem: AnyObject {
  /// Output devices, excluding Shush's own aggregate devices.
  func outputDevices() -> [AudioDevice]
  func processes() -> [AudioProcess]
  func runningApps() -> [RunningApp]
  func defaultOutputUID() -> String?
  func systemOutputUID() -> String?
  func setDefaultOutput(_ uid: String) throws
  func setSystemOutput(_ uid: String) throws
  /// Main volume of a device, 0…1, or nil if it has no software volume.
  func volume(ofDevice uid: String) -> Double?
  func setVolume(_ value: Double, ofDevice uid: String) throws
  /// Called on the main thread whenever devices, defaults, processes or playing state change.
  func startObserving(_ onChange: @escaping @MainActor () -> Void)
  func stopObserving()
}

/// Makes the tap + aggregate device that plays one app at a gain on a device (SPEC §5.2).
@MainActor
protocol TapFactory: AnyObject {
  func makeTap(processObjects: [UInt32], deviceUID: String, label: String) throws -> any TapSession
}

@MainActor
protocol TapSession: AnyObject {
  /// Target gain; the render callback ramps to it within one buffer.
  var gain: Float { get set }
  /// Peak level of the last buffers, 0…1, for the meter.
  var peak: Float { get }
  /// Destroys the IOProc, aggregate device and tap. Safe to call twice.
  func stop()
}
