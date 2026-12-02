import CoreAudio
import Foundation

/// Controls one app (SPEC §5.2): a process tap that silences the app's own output, a private aggregate
/// device on the target output with that tap as input, and an IOProc (C, `RealTime/ShushRender.c`)
/// that plays the tap at the app's gain. Destroyed in reverse order by `stop()`.
final class AppAudioController: TapSession {
  private let log = Log.make("tap")
  private let label: String
  private var tapID = AudioObjectID(kAudioObjectUnknown)
  private var aggregateID = AudioObjectID(kAudioObjectUnknown)
  private var procID: AudioDeviceIOProcID?
  private var context: OpaquePointer?

  /// Plays these processes through Shush. Muted when tapped: the app's own output goes quiet while
  /// we play it ourselves.
  convenience init(processObjects: [AudioObjectID], deviceUID: String, label: String) throws {
    let description = CATapDescription(stereoMixdownOfProcesses: processObjects)
    description.muteBehavior = .mutedWhenTapped
    try self.init(description: description, deviceUID: deviceUID, label: label)
  }

  /// A tap of everything that mutes nothing, for asking for the System Audio Recording permission.
  convenience init(probeOn deviceUID: String) throws {
    let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
    description.muteBehavior = .unmuted
    try self.init(description: description, deviceUID: deviceUID, label: "permission")
  }

  private init(description: CATapDescription, deviceUID: String, label: String) throws {
    self.label = label
    description.uuid = UUID()
    description.name = "\(DeviceMonitor.uidPrefix)tap.\(label)"
    description.isPrivate = true
    do {
      try start(description: description, deviceUID: deviceUID)
    } catch {
      stop()
      throw error
    }
  }

  private func start(description: CATapDescription, deviceUID: String) throws {
    // 1. The tap.
    try CA.check(AudioHardwareCreateProcessTap(description, &tapID), "create tap for \(label)")

    let format: AudioStreamBasicDescription = try CA.get(tapID, CA.address(kAudioTapPropertyFormat))
    guard format.mFormatID == kAudioFormatLinearPCM, format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
      format.mBitsPerChannel == 32
    else {
      throw CoreAudioError(status: kAudioHardwareUnsupportedOperationError, what: "tap format for \(label)")
    }

    // 2. The aggregate device: the target output as its only sub-device, the tap as its input.
    let output = try CA.device(uid: deviceUID)
    let ownInputs: [AudioStreamID] =
      (try? CA.getArray(output, CA.address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput))) ?? []
    let aggregate: [String: Any] = [
      kAudioAggregateDeviceNameKey: "Shush \(label)",
      kAudioAggregateDeviceUIDKey: "\(DeviceMonitor.uidPrefix)aggregate.\(UUID().uuidString)",
      kAudioAggregateDeviceMainSubDeviceKey: deviceUID,
      kAudioAggregateDeviceClockDeviceKey: deviceUID,
      kAudioAggregateDeviceIsPrivateKey: true,
      kAudioAggregateDeviceIsStackedKey: false,
      kAudioAggregateDeviceTapAutoStartKey: true,
      kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: deviceUID]],
      kAudioAggregateDeviceTapListKey: [
        [kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]
      ],
    ]
    try CA.check(
      AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID), "create aggregate for \(label)")

    // 3. The IOProc. The tap's input stream comes after the output device's own input streams.
    let ctx = shush_render_create(UInt32(ownInputs.count))
    context = ctx
    try CA.check(
      AudioDeviceCreateIOProcID(aggregateID, shush_render_ioproc, UnsafeMutableRawPointer(ctx), &procID),
      "create IOProc for \(label)")
    try CA.check(AudioDeviceStart(aggregateID, procID), "start \(label)")
    log.info("tapping \(self.label, privacy: .public) → \(deviceUID, privacy: .public)")
  }

  var gain: Float {
    get { context.map { shush_render_gain($0) } ?? 0 }
    set { if let context { shush_render_set_gain(context, newValue) } }
  }

  var peak: Float { context.map { shush_render_peak($0) } ?? 0 }

  func stop() {
    // AudioDeviceStop waits for a running IOProc to return, so the context is free to go after it.
    if aggregateID != kAudioObjectUnknown, let procID {
      report(AudioDeviceStop(aggregateID, procID), "stop")
      report(AudioDeviceDestroyIOProcID(aggregateID, procID), "destroy IOProc")
    }
    procID = nil
    if aggregateID != kAudioObjectUnknown {
      report(AudioHardwareDestroyAggregateDevice(aggregateID), "destroy aggregate")
      aggregateID = AudioObjectID(kAudioObjectUnknown)
    }
    if tapID != kAudioObjectUnknown {
      report(AudioHardwareDestroyProcessTap(tapID), "destroy tap")
      tapID = AudioObjectID(kAudioObjectUnknown)
    }
    if let context {
      shush_render_destroy(context)
      self.context = nil
    }
  }

  private func report(_ status: OSStatus, _ what: String) {
    guard status != noErr else { return }
    log.error(
      "\(what, privacy: .public) \(self.label, privacy: .public): \(CoreAudioError.describe(status), privacy: .public)")
  }
}

final class CoreAudioTapFactory: TapFactory {
  func makeTap(processObjects: [UInt32], deviceUID: String, label: String) throws -> any TapSession {
    try AppAudioController(processObjects: processObjects, deviceUID: deviceUID, label: label)
  }
}
