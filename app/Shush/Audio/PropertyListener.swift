import CoreAudio
import Foundation

/// One Core Audio property listener, delivered on the main queue. Removed by `cancel()`.
final class PropertyListener {
  private let object: AudioObjectID
  private var address: AudioObjectPropertyAddress
  private var block: AudioObjectPropertyListenerBlock?

  init(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, onChange: @escaping @MainActor () -> Void) throws
  {
    self.object = object
    self.address = address
    let block: AudioObjectPropertyListenerBlock = { _, _ in
      MainActor.assumeIsolated { onChange() }
    }
    try CA.check(
      AudioObjectAddPropertyListenerBlock(object, &self.address, DispatchQueue.main, block),
      "listen to '\(CA.fourCC(address.mSelector))' of \(object)")
    self.block = block
  }

  func cancel() {
    guard let block else { return }
    let status = AudioObjectRemovePropertyListenerBlock(object, &address, DispatchQueue.main, block)
    // A process or device that went away takes its listeners with it; that error is expected.
    if status != noErr && status != kAudioHardwareBadObjectError {
      Log.make("audio").error("remove listener: \(CoreAudioError.describe(status), privacy: .public)")
    }
    self.block = nil
  }
}
