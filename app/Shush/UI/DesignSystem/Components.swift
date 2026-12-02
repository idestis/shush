import AppKit
import SwiftUI

/// An app's icon from its bundle, or a tile with its initial when there's no bundle.
struct AppIcon: View {
  let name: String
  let bundlePath: String?
  var size: CGFloat = Tokens.Size.appIcon

  @MainActor private static var cache: [String: NSImage] = [:]

  var body: some View {
    Group {
      if let image = icon {
        Image(nsImage: image).resizable().interpolation(.high)
      } else {
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
          .fill(Color.white.opacity(0.16))
          .overlay(
            Text(String(name.prefix(1)).uppercased())
              .font(.system(size: size * 0.45, weight: .bold))
              .foregroundStyle(.white))
      }
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }

  private var icon: NSImage? {
    guard let bundlePath else { return nil }
    if let cached = Self.cache[bundlePath] { return cached }
    let image = NSWorkspace.shared.icon(forFile: bundlePath)
    Self.cache[bundlePath] = image
    return image
  }
}

/// Four bars: green and moving while audio flows, flat grey dots when silent or muted (SPEC §3.1).
/// Real peaks when Shush taps the app; otherwise a gentle motion that only says "playing".
struct LevelMeter: View {
  let active: Bool
  let level: () -> Float?
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private static let shape: [CGFloat] = [0.45, 0.75, 1.0, 0.6]

  var body: some View {
    Group {
      if active && !reduceMotion {
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
          bars(heights(at: context.date.timeIntervalSinceReferenceDate))
        }
      } else if active {
        bars(Self.shape)
      } else {
        HStack(spacing: 2.5) {
          ForEach(0..<4, id: \.self) { _ in
            Circle().fill(Color.white.opacity(0.28)).frame(width: 3.5, height: 3.5)
          }
        }
        .frame(height: 18)
      }
    }
    .frame(width: 26, height: 18)
    .accessibilityHidden(true)
  }

  private func heights(at t: TimeInterval) -> [CGFloat] {
    if let peak = level() {
      let base = CGFloat(min(1, sqrt(Double(peak)) * 1.3))
      return Self.shape.enumerated().map { i, s in
        max(0.18, base * (0.7 + 0.3 * s) * (0.85 + 0.15 * CGFloat(sin(t * 9 + Double(i) * 1.7))))
      }
    }
    return Self.shape.enumerated().map { i, s in
      0.35 + 0.55 * s * CGFloat(0.5 + 0.5 * sin(t * (5.5 + Double(i) * 1.3) + Double(i)))
    }
  }

  private func bars(_ heights: [CGFloat]) -> some View {
    HStack(alignment: .bottom, spacing: 2.5) {
      ForEach(Array(heights.enumerated()), id: \.offset) { _, h in
        RoundedRectangle(cornerRadius: 1.5).fill(Tokens.Color.playing).frame(width: 3.5, height: max(4, 18 * h))
      }
    }
    .frame(height: 18, alignment: .bottom)
  }
}

/// Speaker / speaker-slash; red fill when muted.
struct MuteButton: View {
  let muted: Bool
  let appName: String
  var size: CGFloat = Tokens.Size.muteButton
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
        .font(.system(size: size * 0.36, weight: .semibold))
        .foregroundStyle(.white)
        .frame(width: size, height: size)
        .background(
          muted ? Tokens.Color.mutedFill : Tokens.Color.control,
          in: RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous)
        )
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(muted ? String(localized: "Unmute \(appName)") : String(localized: "Mute \(appName)"))
    .accessibilityAddTraits(muted ? .isSelected : [])
  }
}

/// Device icon + short name (+ chevron). Opens the output picker or cycles devices.
struct DeviceButton: View {
  let symbol: String
  let name: String
  var chevron: Bool = true
  var open = false
  var prominent = false
  let accessibilityLabel: String
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
        Text(name).font(Tokens.Font.control).lineLimit(1)
        if chevron {
          Image(systemName: "chevron.down")
            .font(.system(size: 9, weight: .bold))
            .rotationEffect(.degrees(open ? 180 : 0))
            .animation(.easeOut(duration: 0.2), value: open)
        }
      }
      .foregroundStyle(open ? Tokens.Color.segmentSelectedText : .white)
      .padding(.horizontal, 11)
      .frame(height: 30)
      .background(background, in: Capsule())
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(accessibilityLabel)
  }

  private var background: Color {
    if open { return Tokens.Color.segmentSelected }
    return prominent ? Tokens.Color.selection : Tokens.Color.control
  }
}

/// The mocks' slider: thin track, white fill, white knob. A real Slider underneath for VoiceOver and keys.
struct VolumeSlider: View {
  @Binding var value: Double
  let label: String
  var dimmed = false

  var body: some View {
    GeometryReader { g in
      let knob: CGFloat = 20
      let x = CGFloat(value) * (g.size.width - knob)
      ZStack(alignment: .leading) {
        Capsule().fill(Color.white.opacity(0.22)).frame(height: 4)
        Capsule().fill(Color.white.opacity(dimmed ? 0.45 : 1)).frame(width: x + knob / 2, height: 4)
        Circle()
          .fill(dimmed ? Color(white: 0.7) : .white)
          .frame(width: knob, height: knob)
          .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
          .offset(x: x)
      }
      .frame(height: g.size.height)
      .contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 0).onChanged { d in
          let v = (d.location.x - knob / 2) / max(1, g.size.width - knob)
          value = (Double(max(0, min(1, v))) * 100).rounded() / 100
        })
    }
    .frame(height: 22)
    .accessibilityRepresentation {
      Slider(value: $value, in: 0...1, step: 0.05) { Text(label) }
    }
    .accessibilityValue(Text(value, format: .percent.precision(.fractionLength(0))))
  }
}

/// "⌥M mute"-style hint for the footer.
struct KeyHint: View {
  let keys: String
  let label: String

  var body: some View {
    HStack(spacing: 4) {
      Text(keys).fontWeight(.semibold).foregroundStyle(Tokens.Color.primary)
      Text(label).foregroundStyle(Tokens.Color.secondary)
    }
    .font(Tokens.Font.footer)
  }
}

extension Double {
  var percent: String { "\(Int((self * 100).rounded()))%" }
}
