import CoreAudio
import Foundation

/// The real `AudioSystem`: devices and processes from Core Audio, apps from NSWorkspace.
/// Change notifications arrive in bursts (a device change fires several properties), so they are
/// coalesced into one callback per 50 ms.
final class CoreAudioSystem: AudioSystem {
  private let devices = DeviceMonitor()
  private let processMonitor = ProcessMonitor()
  private var onChange: (@MainActor () -> Void)?
  private var pending = false

  init() {
    devices.destroyStaleAggregates()
  }

  func outputDevices() -> [AudioDevice] { devices.outputDevices() }
  func processes() -> [AudioProcess] { processMonitor.processes() }
  func runningApps() -> [RunningApp] { processMonitor.runningApps() }
  func defaultOutputUID() -> String? { devices.defaultOutputUID() }
  func systemOutputUID() -> String? { devices.systemOutputUID() }
  func setDefaultOutput(_ uid: String) throws { try devices.setDefaultOutput(uid) }
  func setSystemOutput(_ uid: String) throws { try devices.setSystemOutput(uid) }
  func volume(ofDevice uid: String) -> Double? { devices.volume(of: uid) }
  func setVolume(_ value: Double, ofDevice uid: String) throws { try devices.setVolume(value, of: uid) }

  func startObserving(_ onChange: @escaping @MainActor () -> Void) {
    self.onChange = onChange
    let changed: @MainActor () -> Void = { [weak self] in self?.scheduleChange() }
    devices.startObserving(changed)
    processMonitor.startObserving(changed)
  }

  func stopObserving() {
    devices.stopObserving()
    processMonitor.stopObserving()
    onChange = nil
  }

  private func scheduleChange() {
    guard !pending else { return }
    pending = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
      MainActor.assumeIsolated {
        guard let self else { return }
        self.pending = false
        self.devices.observeVolume { [weak self] in self?.scheduleChange() }
        self.onChange?()
      }
    }
  }
}
