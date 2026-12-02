import CoreAudio
import Foundation

/// A failed Core Audio call: what we tried and the OSStatus it returned.
nonisolated struct CoreAudioError: LocalizedError, Sendable {
  let status: OSStatus
  let what: String

  var errorDescription: String? { "\(what) failed (\(Self.describe(status)))" }

  /// Four-char codes ('who?', '!dev') read better than numbers.
  static func describe(_ status: OSStatus) -> String {
    let n = UInt32(bitPattern: status)
    let chars = [24, 16, 8, 0].map { UInt8((n >> $0) & 0xFF) }
    if chars.allSatisfy({ $0 >= 32 && $0 < 127 }) { return "'" + String(decoding: chars, as: UTF8.self) + "'" }
    return String(status)
  }
}

/// Thin, throwing wrappers around AudioObject property calls. Every call checks its OSStatus.
nonisolated enum CA {
  static let system = AudioObjectID(kAudioObjectSystemObject)

  static func check(_ status: OSStatus, _ what: @autoclosure () -> String) throws {
    guard status == noErr else { throw CoreAudioError(status: status, what: what()) }
  }

  static func address(
    _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
    _ element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain
  ) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
  }

  static func has(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress) -> Bool {
    var a = address
    return AudioObjectHasProperty(id, &a)
  }

  static func isSettable(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress) -> Bool {
    var a = address
    var settable: DarwinBoolean = false
    return AudioObjectIsPropertySettable(id, &a, &settable) == noErr && settable.boolValue
  }

  /// A fixed-size value (UInt32, Float32, AudioObjectID, AudioStreamBasicDescription…).
  static func get<T>(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress, as: T.Type = T.self) throws -> T {
    var a = address
    var size = UInt32(MemoryLayout<T>.size)
    let p = UnsafeMutableRawPointer.allocate(byteCount: MemoryLayout<T>.size, alignment: MemoryLayout<T>.alignment)
    defer { p.deallocate() }
    try check(AudioObjectGetPropertyData(id, &a, 0, nil, &size, p), "read '\(fourCC(address.mSelector))' of \(id)")
    return p.load(as: T.self)
  }

  static func getArray<T>(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress, of: T.Type = T.self) throws -> [T]
  {
    var a = address
    var size: UInt32 = 0
    try check(AudioObjectGetPropertyDataSize(id, &a, 0, nil, &size), "size of '\(fourCC(address.mSelector))'")
    let count = Int(size) / MemoryLayout<T>.stride
    guard count > 0 else { return [] }
    let p = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<T>.alignment)
    defer { p.deallocate() }
    try check(AudioObjectGetPropertyData(id, &a, 0, nil, &size, p), "read '\(fourCC(address.mSelector))'")
    let n = Int(size) / MemoryLayout<T>.stride
    return (0..<n).map { p.load(fromByteOffset: $0 * MemoryLayout<T>.stride, as: T.self) }
  }

  static func getString(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress) throws -> String {
    var a = address
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    var value: Unmanaged<CFString>?
    try check(
      withUnsafeMutablePointer(to: &value) { AudioObjectGetPropertyData(id, &a, 0, nil, &size, $0) },
      "read '\(fourCC(address.mSelector))' of \(id)")
    return (value?.takeRetainedValue() as String?) ?? ""
  }

  static func set<T>(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress, _ value: T) throws {
    var a = address
    var v = value
    try check(
      withUnsafePointer(to: &v) { AudioObjectSetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<T>.size), $0) },
      "write '\(fourCC(address.mSelector))' of \(id)")
  }

  /// Device UID → object ID.
  static func device(uid: String) throws -> AudioObjectID {
    var a = address(kAudioHardwarePropertyTranslateUIDToDevice)
    var cfUID = uid as CFString
    var id = AudioObjectID(kAudioObjectUnknown)
    var size = UInt32(MemoryLayout<AudioObjectID>.size)
    try check(
      withUnsafePointer(to: &cfUID) {
        AudioObjectGetPropertyData(system, &a, UInt32(MemoryLayout<CFString>.size), $0, &size, &id)
      },
      "find device \(uid)")
    guard id != kAudioObjectUnknown else { throw CoreAudioError(status: kAudioHardwareBadDeviceError, what: uid) }
    return id
  }

  static func uid(of device: AudioObjectID) throws -> String {
    try getString(device, address(kAudioDevicePropertyDeviceUID))
  }

  static func fourCC(_ v: UInt32) -> String {
    String(decoding: [24, 16, 8, 0].map { UInt8((v >> $0) & 0xFF) }, as: UTF8.self)
  }
}
