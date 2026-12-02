import AudioToolbox
import CoreAudio
import Foundation

/// Output devices, the default and system-sounds devices, and the main volume (SPEC §4, §5.4).
final class DeviceMonitor {
  /// Every aggregate device Shush creates has a UID with this prefix, so leftovers can be found.
  static let uidPrefix = "com.shush."

  private let log = Log.make("devices")
  private var listeners: [PropertyListener] = []
  private var volumeListeners: [PropertyListener] = []
  private var volumeDevice: AudioObjectID = kAudioObjectUnknown

  func outputDevices() -> [AudioDevice] {
    let ids: [AudioObjectID]
    do {
      ids = try CA.getArray(CA.system, CA.address(kAudioHardwarePropertyDevices))
    } catch {
      log.error("device list: \(error.localizedDescription, privacy: .public)")
      return []
    }
    return ids.compactMap { id in
      do {
        let streams: [AudioStreamID] = try CA.getArray(
          id, CA.address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput))
        guard !streams.isEmpty else { return nil }
        let uid = try CA.uid(of: id)
        guard !uid.hasPrefix(Self.uidPrefix) else { return nil }
        // Hidden helpers (e.g. the system's own aggregate for screen sharing) can't be the default output.
        let canBeDefault: UInt32 =
          (try? CA.get(id, CA.address(kAudioDevicePropertyDeviceCanBeDefaultDevice, kAudioObjectPropertyScopeOutput)))
          ?? 1
        guard canBeDefault != 0 else { return nil }
        let name = try CA.getString(id, CA.address(kAudioObjectPropertyName))
        let transport: UInt32 = (try? CA.get(id, CA.address(kAudioDevicePropertyTransportType))) ?? 0
        return AudioDevice(objectID: id, uid: uid, name: name, transport: Self.transport(transport))
      } catch {
        log.error("device \(id): \(error.localizedDescription, privacy: .public)")
        return nil
      }
    }
  }

  static func transport(_ t: UInt32) -> AudioDevice.Transport {
    switch t {
    case kAudioDeviceTransportTypeBuiltIn: .builtIn
    case kAudioDeviceTransportTypeUSB: .usb
    case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: .bluetooth
    case kAudioDeviceTransportTypeAirPlay: .airPlay
    case kAudioDeviceTransportTypeHDMI: .hdmi
    case kAudioDeviceTransportTypeDisplayPort: .displayPort
    case kAudioDeviceTransportTypeThunderbolt: .thunderbolt
    case kAudioDeviceTransportTypeVirtual: .virtual
    case kAudioDeviceTransportTypeAggregate, kAudioDeviceTransportTypeAutoAggregate: .aggregate
    default: .other
    }
  }

  func defaultOutput() -> AudioObjectID? {
    try? CA.get(CA.system, CA.address(kAudioHardwarePropertyDefaultOutputDevice), as: AudioObjectID.self)
  }

  func defaultOutputUID() -> String? { uid(kAudioHardwarePropertyDefaultOutputDevice) }
  func systemOutputUID() -> String? { uid(kAudioHardwarePropertyDefaultSystemOutputDevice) }

  private func uid(_ selector: AudioObjectPropertySelector) -> String? {
    do {
      let id: AudioObjectID = try CA.get(CA.system, CA.address(selector))
      guard id != kAudioObjectUnknown else { return nil }
      return try CA.uid(of: id)
    } catch {
      log.error("'\(CA.fourCC(selector), privacy: .public)': \(error.localizedDescription, privacy: .public)")
      return nil
    }
  }

  func setDefaultOutput(_ uid: String) throws {
    try CA.set(CA.system, CA.address(kAudioHardwarePropertyDefaultOutputDevice), try CA.device(uid: uid))
  }

  func setSystemOutput(_ uid: String) throws {
    try CA.set(CA.system, CA.address(kAudioHardwarePropertyDefaultSystemOutputDevice), try CA.device(uid: uid))
  }

  // MARK: - Volume

  private static let virtualMain = CA.address(
    kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeOutput)

  /// The volume slider in Control Center: the virtual main volume, else the main or per-channel scalar.
  func volume(of uid: String) -> Double? {
    guard let id = try? CA.device(uid: uid) else { return nil }
    if CA.has(id, Self.virtualMain), let v: Float32 = try? CA.get(id, Self.virtualMain) { return Double(v) }
    let channels = volumeElements(id)
    let values = channels.compactMap { el -> Float32? in
      try? CA.get(id, CA.address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput, el))
    }
    return values.isEmpty ? nil : Double(values.reduce(0, +) / Float32(values.count))
  }

  func setVolume(_ value: Double, of uid: String) throws {
    let id = try CA.device(uid: uid)
    let v = Float32(max(0, min(1, value)))
    if CA.isSettable(id, Self.virtualMain) {
      try CA.set(id, Self.virtualMain, v)
      return
    }
    let elements = volumeElements(id)
    guard !elements.isEmpty else {
      throw CoreAudioError(status: kAudioHardwareUnknownPropertyError, what: "set volume of \(uid)")
    }
    for el in elements {
      try CA.set(id, CA.address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput, el), v)
    }
  }

  private func volumeElements(_ id: AudioObjectID) -> [AudioObjectPropertyElement] {
    let main = kAudioObjectPropertyElementMain
    if CA.isSettable(id, CA.address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput, main)) {
      return [main]
    }
    return [1, 2].filter {
      CA.isSettable(id, CA.address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput, $0))
    }
  }

  // MARK: - Cleanup and observing

  /// Private aggregate devices die with their process, but a crash mid-create or a public one from an
  /// older build could survive. Anything with our UID prefix at launch is stale.
  func destroyStaleAggregates() {
    let ids: [AudioObjectID] = (try? CA.getArray(CA.system, CA.address(kAudioHardwarePropertyDevices))) ?? []
    for id in ids {
      guard let uid = try? CA.uid(of: id), uid.hasPrefix(Self.uidPrefix) else { continue }
      let status = AudioHardwareDestroyAggregateDevice(id)
      if status == noErr {
        log.info("removed stale aggregate \(uid, privacy: .public)")
      } else {
        log.error("stale aggregate \(uid, privacy: .public): \(CoreAudioError.describe(status), privacy: .public)")
      }
    }
  }

  func startObserving(_ onChange: @escaping @MainActor () -> Void) {
    stopObserving()
    for selector in [
      kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice,
      kAudioHardwarePropertyDefaultSystemOutputDevice,
    ] {
      do {
        listeners.append(try PropertyListener(CA.system, CA.address(selector), onChange: onChange))
      } catch {
        log.error("\(error.localizedDescription, privacy: .public)")
      }
    }
    observeVolume(onChange)
  }

  /// The main volume listener follows the default output.
  func observeVolume(_ onChange: @escaping @MainActor () -> Void) {
    let id = defaultOutput() ?? kAudioObjectUnknown
    guard id != volumeDevice else { return }
    volumeListeners.forEach { $0.cancel() }
    volumeListeners = []
    volumeDevice = id
    guard id != kAudioObjectUnknown else { return }
    let addresses =
      CA.has(id, Self.virtualMain)
      ? [Self.virtualMain] : [CA.address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput)]
    for a in addresses {
      if let l = try? PropertyListener(id, a, onChange: onChange) { volumeListeners.append(l) }
    }
  }

  func stopObserving() {
    (listeners + volumeListeners).forEach { $0.cancel() }
    listeners = []
    volumeListeners = []
    volumeDevice = kAudioObjectUnknown
  }
}
