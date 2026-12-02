import AppKit
import SwiftUI

/// "Music → AirPods Max": a glass pill at the top right of the active screen, 2.2 s (SPEC §3.1).
/// The fallback for `Notifier` when notifications aren't allowed.
final class ToastController {
  private let state: AppState
  var isEnabled = true {
    didSet { if !isEnabled { panel?.orderOut(nil) } }
  }
  private var panel: NSPanel?
  private var hosting: NSHostingView<ToastView>?

  init(state: AppState) {
    self.state = state
    observe()
  }

  private func observe() {
    withObservationTracking {
      _ = state.toast
    } onChange: { [weak self] in
      DispatchQueue.main.async {
        MainActor.assumeIsolated {
          self?.update()
          self?.observe()
        }
      }
    }
  }

  private func update() {
    guard isEnabled, let toast = state.toast else {
      panel?.orderOut(nil)
      return
    }
    let panel = self.panel ?? makePanel()
    self.panel = panel
    let view = ToastView(text: toast.text, id: toast.id)
    if let hosting {
      hosting.rootView = view
    } else {
      let h = NSHostingView(rootView: view)
      hosting = h
      panel.contentView = h
    }
    let size = hosting?.fittingSize ?? CGSize(width: 300, height: 60)
    let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
    let visible = screen?.visibleFrame ?? .zero
    panel.setFrame(
      NSRect(
        x: visible.maxX - size.width - 4, y: visible.maxY - size.height - 4, width: size.width, height: size.height),
      display: true)
    panel.orderFrontRegardless()
    NSAccessibility.post(
      element: NSApp as Any, notification: .announcementRequested,
      userInfo: [.announcement: toast.text, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
  }

  private func makePanel() -> NSPanel {
    let p = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: 300, height: 60), styleMask: [.nonactivatingPanel, .borderless],
      backing: .buffered, defer: true)
    p.level = .statusBar
    p.backgroundColor = .clear
    p.isOpaque = false
    p.hasShadow = false
    p.ignoresMouseEvents = true
    p.appearance = NSAppearance(named: .darkAqua)
    p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
    return p
  }
}

struct ToastView: View {
  let text: String
  let id: UUID
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var shown = false

  var body: some View {
    Text(text)
      .font(.system(size: 13, weight: .semibold))
      .foregroundStyle(.white)
      .lineLimit(2)
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .frame(maxWidth: 420)
      .glassPanel(radius: 20)
      .environment(\.colorScheme, .dark)
      .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
      .padding(20)
      .scaleEffect(shown || reduceMotion ? 1 : 0.96)
      .offset(y: shown || reduceMotion ? 0 : -8)
      .opacity(shown || reduceMotion ? 1 : 0)
      .onAppear { appear() }
      .onChange(of: id) {
        shown = false
        appear()
      }
  }

  private func appear() {
    withAnimation(.easeOut(duration: 0.25)) { shown = true }
  }
}
