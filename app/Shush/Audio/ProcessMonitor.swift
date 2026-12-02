import AppKit
import CoreAudio
import Darwin

/// Core Audio process objects and their playing state (SPEC §5.1). Event-driven: listens to the
/// process list and to each process's IsRunningOutput, never polls.
final class ProcessMonitor {
  private let log = Log.make("processes")
  private var listListener: PropertyListener?
  private var runningListeners: [AudioObjectID: PropertyListener] = [:]
  private var onChange: (@MainActor () -> Void)?

  func processObjects() -> [AudioObjectID] {
    do {
      return try CA.getArray(CA.system, CA.address(kAudioHardwarePropertyProcessObjectList))
    } catch {
      log.error("process list: \(error.localizedDescription, privacy: .public)")
      return []
    }
  }

  func processes() -> [AudioProcess] {
    processObjects().compactMap { id in
      do {
        let pid: pid_t = try CA.get(id, CA.address(kAudioProcessPropertyPID))
        let bundleID = try? CA.getString(id, CA.address(kAudioProcessPropertyBundleID))
        let running: UInt32 = try CA.get(id, CA.address(kAudioProcessPropertyIsRunningOutput))
        return AudioProcess(
          objectID: id, pid: pid, bundleID: bundleID?.isEmpty == false ? bundleID : nil, path: Self.path(of: pid),
          isRunningOutput: running != 0)
      } catch {
        // Processes come and go between listing and reading; that's not worth more than a debug line.
        log.debug("process \(id): \(error.localizedDescription, privacy: .public)")
        return nil
      }
    }
  }

  func runningApps() -> [RunningApp] {
    NSWorkspace.shared.runningApplications.map { app in
      RunningApp(
        pid: app.processIdentifier, bundleID: app.bundleIdentifier, bundlePath: app.bundleURL?.path,
        name: app.localizedName ?? app.bundleURL?.deletingPathExtension().lastPathComponent ?? "App")
    }
  }

  static func path(of pid: pid_t) -> String? {
    var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
    let n = proc_pidpath(pid, &buffer, UInt32(buffer.count))
    guard n > 0 else { return nil }
    return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
  }

  func startObserving(_ onChange: @escaping @MainActor () -> Void) {
    stopObserving()
    self.onChange = onChange
    do {
      listListener = try PropertyListener(CA.system, CA.address(kAudioHardwarePropertyProcessObjectList)) {
        [weak self] in
        self?.syncRunningListeners()
        onChange()
      }
    } catch {
      log.error("\(error.localizedDescription, privacy: .public)")
    }
    syncRunningListeners()
  }

  /// One IsRunningOutput listener per live process object.
  private func syncRunningListeners() {
    guard let onChange else { return }
    let live = Set(processObjects())
    for (id, l) in runningListeners where !live.contains(id) {
      l.cancel()
      runningListeners[id] = nil
    }
    for id in live where runningListeners[id] == nil {
      do {
        runningListeners[id] = try PropertyListener(
          id, CA.address(kAudioProcessPropertyIsRunningOutput), onChange: onChange)
      } catch {
        log.debug("\(error.localizedDescription, privacy: .public)")
      }
    }
  }

  func stopObserving() {
    listListener?.cancel()
    listListener = nil
    runningListeners.values.forEach { $0.cancel() }
    runningListeners = [:]
    onChange = nil
  }
}
