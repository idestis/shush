import KeyboardShortcuts

extension KeyboardShortcuts.Name {
  /// Opens and closes the Quick Mixer. Default ⌥⌘A (SPEC §3.1).
  static let toggleQuickMixer = Self("toggleQuickMixer", initial: .init(.a, modifiers: [.option, .command]))
}

/// Global shortcuts and what they do.
enum Hotkeys {
  static func install(toggleMixer: @escaping @MainActor () -> Void) {
    KeyboardShortcuts.onKeyUp(for: .toggleQuickMixer) { toggleMixer() }
  }
}
