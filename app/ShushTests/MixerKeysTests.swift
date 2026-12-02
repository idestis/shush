import Testing

@testable import ShushTests

@Suite struct MixerKeysTests {
  @Test func arrowsMoveAndClampAndClosePicker() {
    var s = MixerKeys.State(pickerOpen: true)
    #expect(MixerKeys.reduce(&s, .down, rows: 3, devices: 2) == .none)
    #expect(s.selection == 1 && !s.pickerOpen)
    _ = MixerKeys.reduce(&s, .down, rows: 3, devices: 2)
    _ = MixerKeys.reduce(&s, .down, rows: 3, devices: 2)
    #expect(s.selection == 2)
    _ = MixerKeys.reduce(&s, .up, rows: 3, devices: 2)
    #expect(s.selection == 1)
  }

  @Test func leftRightChangeVolume() {
    var s = MixerKeys.State()
    #expect(MixerKeys.reduce(&s, .right, rows: 1, devices: 1) == .volume(0.05))
    #expect(MixerKeys.reduce(&s, .left, rows: 1, devices: 1) == .volume(-0.05))
    #expect(MixerKeys.reduce(&s, .left, rows: 0, devices: 1) == .none)
  }

  @Test func routeNeedsAnExistingDevice() {
    var s = MixerKeys.State(pickerOpen: true)
    #expect(MixerKeys.reduce(&s, .route(1), rows: 2, devices: 2) == .route(1))
    #expect(!s.pickerOpen)
    #expect(MixerKeys.reduce(&s, .route(2), rows: 2, devices: 2) == .none)
  }

  @Test func escapeClosesPickerThenClearsSearchThenCloses() {
    var s = MixerKeys.State(selection: 2, pickerOpen: true, query: "mu")
    #expect(MixerKeys.reduce(&s, .escape, rows: 3, devices: 1) == .none)
    #expect(!s.pickerOpen && s.query == "mu")
    #expect(MixerKeys.reduce(&s, .escape, rows: 3, devices: 1) == .none)
    #expect(s.query.isEmpty && s.selection == 0)
    #expect(MixerKeys.reduce(&s, .escape, rows: 3, devices: 1) == .close)
  }

  @Test func pickerAndExpand() {
    var s = MixerKeys.State(expanded: false)
    _ = MixerKeys.reduce(&s, .picker, rows: 1, devices: 1)
    #expect(s.pickerOpen && s.expanded)
    _ = MixerKeys.reduce(&s, .toggleExpand, rows: 1, devices: 1)
    #expect(!s.expanded && !s.pickerOpen)
  }

  @Test func selectionClampsWhenRowsShrink() {
    var s = MixerKeys.State(selection: 5)
    #expect(MixerKeys.reduce(&s, .mute, rows: 2, devices: 1) == .toggleMute)
    #expect(s.selection == 1)
  }
}
