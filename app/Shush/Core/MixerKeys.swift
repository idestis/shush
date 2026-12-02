import Foundation

/// The overlay's keyboard map as a pure reducer (SPEC §3.1). The panel turns key events into `Key`s,
/// this decides what they mean, and `OverlayModel` performs the returned `Command`.
nonisolated enum MixerKeys {
  enum Key: Hashable, Sendable {
    case up, down, left, right
    case mute, solo, picker
    /// ⌥1…⌥9, zero-based.
    case route(Int)
    case toggleExpand, escape, undo
  }

  enum Command: Hashable, Sendable {
    case none
    case volume(Double)
    case toggleMute
    case solo
    case route(Int)
    case undo
    case close
  }

  struct State: Hashable, Sendable {
    var selection = 0
    var pickerOpen = false
    var expanded = true
    var query = ""
  }

  static let volumeStep = 0.05

  static func reduce(_ s: inout State, _ key: Key, rows: Int, devices: Int) -> Command {
    s.selection = rows == 0 ? 0 : min(max(0, s.selection), rows - 1)
    switch key {
    case .up, .down:
      guard rows > 0 else { return .none }
      s.selection = min(max(0, s.selection + (key == .down ? 1 : -1)), rows - 1)
      s.pickerOpen = false
      return .none
    case .left, .right:
      return rows > 0 ? .volume(key == .right ? volumeStep : -volumeStep) : .none
    case .mute:
      return rows > 0 ? .toggleMute : .none
    case .solo:
      return rows > 0 ? .solo : .none
    case .picker:
      guard rows > 0 else { return .none }
      s.pickerOpen.toggle()
      if s.pickerOpen { s.expanded = true }
      return .none
    case .route(let n):
      guard rows > 0, n >= 0, n < devices else { return .none }
      s.pickerOpen = false
      return .route(n)
    case .toggleExpand:
      guard rows > 0 else { return .none }
      s.expanded.toggle()
      if !s.expanded { s.pickerOpen = false }
      return .none
    case .undo:
      return .undo
    case .escape:
      if s.pickerOpen {
        s.pickerOpen = false
        return .none
      }
      if !s.query.isEmpty {
        s.query = ""
        s.selection = 0
        return .none
      }
      return .close
    }
  }
}
