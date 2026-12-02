import SwiftUI

/// Values from design/tokens.json. 1 px in the mocks = 1 pt here.
enum Tokens {
  enum Color {
    static let primary = SwiftUI.Color.white
    static let secondary = SwiftUI.Color.white.opacity(0.70)
    static let tertiary = SwiftUI.Color.white.opacity(0.55)
    static let selection = SwiftUI.Color(hex: 0x0A84FF)
    static let focusRing = SwiftUI.Color(hex: 0x64B5FF)
    static let playing = SwiftUI.Color(hex: 0x30D158)
    static let mutedFill = SwiftUI.Color(red: 1, green: 69 / 255, blue: 58 / 255).opacity(0.55)
    static let control = SwiftUI.Color.white.opacity(0.10)
    static let controlHover = SwiftUI.Color.white.opacity(0.14)
    static let rowSelected = SwiftUI.Color.white.opacity(0.14)
    static let segmentTrack = SwiftUI.Color.black.opacity(0.20)
    static let segmentSelected = SwiftUI.Color.white.opacity(0.92)
    static let segmentSelectedText = SwiftUI.Color(hex: 0x111111)
    static let deviceCircle = SwiftUI.Color.white.opacity(0.14)
    static let panelTint = SwiftUI.Color(red: 36 / 255, green: 36 / 255, blue: 48 / 255).opacity(0.46)
    static let panelBorder = SwiftUI.Color.white.opacity(0.20)
    /// Reduce Transparency: solid panel fill (SPEC §9).
    static let solidPanel = SwiftUI.Color(hex: 0x1C1C22)
  }

  enum Radius {
    static let panel: CGFloat = 28
    static let searchField: CGFloat = 18
    static let row: CGFloat = 18
    static let trayPanel: CGFloat = 24
    static let trayRow: CGFloat = 14
    static let appIcon: CGFloat = 10
    static let control: CGFloat = 12
  }

  enum Size {
    static let overlayWidth: CGFloat = 680
    static let overlayTopOffset: CGFloat = 118
    static let trayWidth: CGFloat = 360
    static let appIcon: CGFloat = 38
    static let trayAppIcon: CGFloat = 30
    static let panelPadding: CGFloat = 10
    static let rowHeight: CGFloat = 58
    static let chipHeight: CGFloat = 30
    static let segmentHeight: CGFloat = 34
    static let deviceCircle: CGFloat = 26
    static let muteButton: CGFloat = 40
  }

  enum Font {
    static let search = SwiftUI.Font.system(size: 21, weight: .medium)
    static let rowTitle = SwiftUI.Font.system(size: 15, weight: .semibold)
    static let rowSubtitle = SwiftUI.Font.system(size: 12.5)
    static let control = SwiftUI.Font.system(size: 12, weight: .semibold)
    static let chip = SwiftUI.Font.system(size: 13, weight: .semibold)
    static let footer = SwiftUI.Font.system(size: 12)
  }

  enum Symbol {
    static let all = "square.grid.2x2"
    static let playing = "waveform"
    static let muted = "speaker.slash"
  }

  static let toastDuration: TimeInterval = 2.2
}

extension Color {
  init(hex: UInt32) {
    self.init(
      red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
  }
}
