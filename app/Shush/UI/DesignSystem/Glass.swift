import AppKit
import SwiftUI

/// Dark glass for panels (SPEC §6): Liquid Glass on macOS 26 and later, `NSVisualEffectView` before,
/// a solid fill with Reduce Transparency.
struct GlassBackground: ViewModifier {
  let radius: CGFloat
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    if reduceTransparency {
      content
        .background(Tokens.Color.solidPanel, in: shape)
        .overlay(shape.strokeBorder(Tokens.Color.panelBorder))
    } else if #available(macOS 26.0, *) {
      content.glassEffect(.regular.tint(Tokens.Color.panelTint), in: shape)
    } else {
      content
        .background(Tokens.Color.panelTint, in: shape)
        .background(VisualEffect().clipShape(shape))
        .overlay(shape.strokeBorder(Tokens.Color.panelBorder))
        .overlay(alignment: .top) {
          // Inner top highlight from tokens.json › glass.panel.innerHighlight.
          shape.strokeBorder(
            LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center), lineWidth: 1
          )
        }
    }
  }
}

extension View {
  func glassPanel(radius: CGFloat) -> some View { modifier(GlassBackground(radius: radius)) }
}

/// Behind-window blur for macOS 14 and 15.
struct VisualEffect: NSViewRepresentable {
  func makeNSView(context: Context) -> NSVisualEffectView {
    let v = NSVisualEffectView()
    v.material = .hudWindow
    v.blendingMode = .behindWindow
    v.state = .active
    v.appearance = NSAppearance(named: .vibrantDark)
    return v
  }

  func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// Transparent room around a panel for its SwiftUI shadow. The window server's shadow follows the square
/// window bounds and shows as a grey frame around rounded glass, so panels turn it off and draw their own.
enum PanelShadow {
  static let margin: CGFloat = 60
}

extension View {
  /// tokens.json › glass.panel.shadow: 0 40px 100px rgba(0,0,0,.5), softened so it fits the margin.
  func panelShadow() -> some View {
    self
      .shadow(color: .black.opacity(0.18), radius: 1, y: 0.5)
      .shadow(color: .black.opacity(0.35), radius: 26, y: 16)
      .padding(PanelShadow.margin)
  }
}

/// A borderless panel that takes keys without activating Shush, so the app you were in keeps focus.
final class KeyPanel: NSPanel {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }

  static func make(width: CGFloat) -> KeyPanel {
    let p = KeyPanel(
      contentRect: NSRect(x: 0, y: 0, width: width, height: 200),
      styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView], backing: .buffered, defer: true)
    p.isFloatingPanel = true
    p.level = .popUpMenu
    p.backgroundColor = .clear
    p.isOpaque = false
    p.hasShadow = false
    p.hidesOnDeactivate = false
    p.isReleasedWhenClosed = false
    p.appearance = NSAppearance(named: .darkAqua)
    p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
    return p
  }
}

/// Reports a view's height so an AppKit panel can fit it with the top edge fixed.
struct HeightKey: PreferenceKey {
  static let defaultValue: CGFloat = 0
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

extension View {
  func reportHeight(_ onChange: @escaping (CGFloat) -> Void) -> some View {
    background(GeometryReader { g in Color.clear.preference(key: HeightKey.self, value: g.size.height) })
      .onPreferenceChange(HeightKey.self) { h in onChange(h) }
  }
}
