# Shush — Product & Technical Spec

> Per-app volume, mute and output routing for macOS.
> Tagline: **Tell any app to hush.**

Status: design approved (Midnight + coral icon, fade-to-dots menu bar glyph); v0.1 implements M0–M4 and most of M5.
Visual source of truth: `mocks/` (open the `.html` files in a browser) and `design/tokens.json`.

---

## 1. Problem

macOS has no volume mixer. Every app plays at the system volume, to the one default output device.
You can send *system sound effects* to another device (System Settings › Sound › "Play sound effects through"),
but you can't:

- set one app quieter than another,
- mute a single app,
- send one app to headphones while the rest stays on the speakers.

Shush adds all three, and makes them fast enough to use mid-meeting: one shortcut, type two letters, done.

## 2. Platform & constraints

| Item | Decision |
|---|---|
| Minimum macOS | **14.2** (first release with Core Audio process taps). |
| Designed for | macOS 26 / 27 (Liquid Glass). On 14–15, fall back to `NSVisualEffectView` materials. |
| Language / UI | Swift 6, SwiftUI, with AppKit where SwiftUI can't do it (floating panel, status item details). |
| App type | Menu bar agent (`LSUIElement = YES`), no Dock icon by default (optional setting to show it). |
| Distribution | Developer ID + notarization, outside the Mac App Store for v1 (taps + aggregate devices are simpler without the sandbox). Revisit App Store later. |
| Permissions | **System Audio Recording** (`NSAudioCaptureUsageDescription` in Info.plist). Required for taps. macOS may show a recording indicator; explain this in onboarding. |
| Dependencies | `sindresorhus/KeyboardShortcuts` (global hotkey + recorder UI). Optionally `LaunchAtLogin-Modern`. Nothing else. |

## 3. Surfaces

### 3.1 Quick Mixer overlay — the main surface
Mock: `mocks/overlay.html`, screenshots `mocks/screenshots/overlay*.png`.

- Opened by a global shortcut, default **⌥⌘A** (user-configurable).
- A floating, non-activating `NSPanel` centered horizontally on the screen that contains the mouse pointer, ~118 pt below the top. Width 680 pt. Shows above full-screen apps (`.fullScreenAuxiliary`, `.canJoinAllSpaces`).
- Closes on Esc (when the search field is empty and no picker is open), on clicking outside, or on the shortcut again.
- Focus starts in the search field.

**Anatomy, top to bottom**

1. **Search field** — placeholder "Find an app making sound…". Right side: a green "N playing" pill.
2. **Filter chips** — All · Playing · Muted · one chip per output device that currently has apps (icon + name + count). Single-select.
3. **App list** — one row per app (not per process; see §5.3), ordered: playing first, then by most recently active.
4. **Footer** — keyboard hints on the left; "System sounds → ‹device›" on the right.

**Row (collapsed), 58 pt tall**
`[app icon 38] [name / subtitle] … [level meter] [output button] [volume %] [mute button]`

- Subtitle: what is playing if known (Now Playing info is not reliably available to third-party apps; use window title or "Playing" / "Paused" / "Silent" as fallback).
- Level meter: 4 bars, animated green while audio flows; flat grey when silent or muted.
- **Output button**: device icon + short name + chevron. Opens the output picker (below). This is the only way the picker appears.
- Volume %: shows "Muted" when muted.
- Mute button: speaker / speaker-slash; red fill when muted. Muted rows render at 62% opacity.

**Row (selected / expanded)**
- Selected row has a lighter fill and expands to show:
  - **Output picker** (only after clicking the output button or ⌥D): a full-width segmented control, equal-width segments, one per available output device. Each segment: device symbol in a 26 pt circle + short name (+ battery % for Bluetooth headphones if we can get it). Selected segment = white pill, blue circle. Choosing a device routes the app, closes the picker and shows a toast.
  - **Volume row**: "Volume" label, full-width slider (0–100%), "Solo ⌥S" button.
- Expanded content spans the full row width (aligned with the app icon's left edge and the mute button's right edge). No empty left gutter.

**Toast**: a short native macOS notification (Shush icon, "‹App› → ‹Device›"), removed after ~2.5 s. If notifications are not allowed, a top-right glass pill that auto-hides after 2.2 s.

**Keyboard map (overlay)**

| Key | Action |
|---|---|
| typing | filter apps by name / subtitle |
| ↑ / ↓ | select row (closes picker) |
| ← / → | volume −/+ 5% on selected row (unmutes) |
| ⌥M | mute / unmute selected |
| ⌥S | solo selected (mute all other apps, not system sounds) |
| ⌥D | open / close output picker for selected |
| ⌥1 … ⌥9 | route selected app to device N (picker order) |
| Return | expand / collapse selected row |
| Esc | close picker → clear search → close overlay |

### 3.2 Menu bar tray
Mock: `mocks/tray.html`.

- `NSStatusItem` with the template glyph `assets/menubar/` (fade-to-dots). Highlighted capsule while open.
- Click opens a 360 pt glass popover (SwiftUI `MenuBarExtra(.window)` is acceptable).
- Sections:
  1. **Output** — main output device (button cycles / menu of devices) + master volume slider.
  2. **Apps playing** — compact rows: icon 30, name, subtitle, output badge (click = next device; long-press / right-click = full device menu), mute button; second line = slider + %.
  3. **System sounds** row — route for alerts & UI sounds.
  4. Footer — "Open Quick Mixer ⌥⌘A" and Settings (gear).

### 3.3 Settings window (not mocked yet)
- General: shortcut recorder, launch at login, show in Dock, overlay screen (mouse / main).
- Apps: remembered per-app settings, with "Forget".
- Devices: rename short names, hide devices, order (defines ⌥1…⌥9).
- Permissions: status of System Audio Recording, button to open System Settings.

### 3.4 Later
- Notch / Dynamic Island presentation of the same overlay on supported MacBooks (MacBook Pro with PROLED XDR has a Dynamic Island). Only if Apple opens Live Activities / island APIs on macOS to third parties; otherwise an overlay anchored at the notch.
- Volume boost above 100%, per-app EQ, input (mic) routing. **Not in v1.**

## 4. Behaviour rules

- **Persistence**: per app, keyed by bundle ID: volume, muted, output device UID. Re-applied when the app starts making sound again.
- **Device disappears** (AirPods disconnect): apps routed to it fall back to the current default output; show a toast "AirPods Max disconnected — Music moved to MacBook Pro". When the device returns, restore the remembered route.
- **Default-output apps**: apps with no explicit route follow the system default output; don't tap them at all if volume is 100%, not muted and on default (zero overhead for untouched apps).
- **System sounds route**: reads/writes the system "sound effects" device (`kAudioHardwarePropertyDefaultSystemOutputDevice`).
- **Master output**: reads/writes the default output device and its volume (`kAudioHardwarePropertyDefaultOutputDevice`, `kAudioHardwareServiceDeviceProperty_VirtualMainVolume`).
- Solo is a one-shot action (mutes others); it is not a persistent mode. Undo with ⌘Z within the overlay session.

## 5. Architecture

```
ShushApp (SwiftUI App, LSUIElement)
├─ AppState (@Observable, @MainActor)            ← single source of truth for UI
├─ Audio/
│  ├─ DeviceMonitor        output devices, default/system devices, change listeners
│  ├─ ProcessMonitor       audio process objects, running-output state, app grouping
│  ├─ AppAudioController   one per controlled app: tap + aggregate device + IOProc + gain
│  └─ LevelMeter           RMS per app for the meter (from the tap buffers)
├─ Persistence/            per-app prefs (UserDefaults or a small JSON file)
├─ UI/
│  ├─ Overlay/             NSPanel host + SwiftUI views (search, chips, rows, picker, toast)
│  ├─ Tray/                status item + popover views
│  ├─ Settings/
│  └─ DesignSystem/        tokens from design/tokens.json, glass modifiers, symbols
└─ Hotkeys/                KeyboardShortcuts names + handlers
```

### 5.1 Discovering audio apps
- `kAudioHardwarePropertyProcessObjectList` on `kAudioObjectSystemObject` → process objects.
- Per process: `kAudioProcessPropertyPID`, `kAudioProcessPropertyBundleID`, `kAudioProcessPropertyIsRunningOutput`.
- Listen for changes on the list and on `IsRunningOutput` to update the "Playing" state without polling.

### 5.2 Controlling one app (volume, mute, route)
For each app the user has changed:
1. Create a `CATapDescription` for the app's process object IDs, `muteBehavior = .mutedWhenTapped` (original output silenced while we play it ourselves), private.
2. `AudioHardwareCreateProcessTap` → tap ID; read its format (`kAudioTapPropertyFormat`).
3. Create a **private aggregate device** whose main sub-device is the target output device and whose tap list (`kAudioAggregateDeviceTapListKey`) contains the tap. Enable drift compensation on the tap.
4. Install an IOProc on the aggregate device that copies tap input → device output, multiplied by the app's gain (0 when muted). Keep the render path allocation-free and lock-free (gain as an atomic float).
5. Changing route = tear down and rebuild the aggregate device on the new output device (crossfade if cheap; a short gap is acceptable in v1).
6. Restoring an app to "100%, unmuted, default device" destroys its tap and aggregate device.

Verify every constant above against the current SDK headers (`CoreAudio/AudioHardwareTapping.h`, `CATapDescription.h`) before relying on it; Apple's sample "Capturing system audio with Core Audio taps" is the reference.

### 5.3 Grouping processes into apps
Many apps play audio from helper processes (Safari/WebKit `com.apple.WebKit.GPU`, Chrome/Electron `… Helper`). Group by:
1. the responsible app (`responsibility_get_pid_responsible_for_pid` is private; prefer walking to the parent app bundle via `NSRunningApplication` / bundle path prefix),
2. fall back to bundle-ID prefix matching,
3. show helpers under their app's icon and name; one row per app, one tap covering all its process objects.

### 5.4 Device presentation
- Name: `kAudioObjectPropertyName` (full) and a short name (user-editable; default = name without "Speakers").
- Symbol by transport type (`kAudioDevicePropertyTransportType`) and model where available — mapping in `design/tokens.json › deviceSymbols`.
- Battery for Bluetooth headphones is optional; there's no Core Audio property for it. Skip if it needs private API.

### 5.5 Performance budget
- Idle (nothing controlled): < 0.5% CPU, no taps.
- Per controlled app: one tap + one aggregate device; target < 1% CPU each on Apple silicon.
- Overlay open → first frame < 100 ms. Keep `AppState` updates coalesced (≤ 30 Hz for meters).

## 6. Design summary
Full values in `design/tokens.json`. Key points:
- Dark glass panels: tint `rgba(36,36,48,.46)`, blur 48, saturation 190%, 1 pt white 20% border, top inner highlight. On macOS 26+ use `.glassEffect()` and match the look rather than the numbers.
- Radii are concentric: panel 28 → row 18 → controls 12 → pills fully round.
- System font (SF Pro). Device and filter icons are SF Symbols (names in tokens).
- Selection = white pill with dark text; active device = blue circle (`#0a84ff`), matching Control Center's Sound menu.
- Brand coral `#ff6b5e` is used only for brand (icon dots, wordmark period), never for UI state.

## 7. Brand assets (in `assets/`)
- App icon: Midnight + coral, three rising white bars, two coral dots fading out.
  `AppIcon.appiconset` is ready to drop into an asset catalog. For macOS 26 Icon Composer, use the three layers in `icon-composer-layers/` (background, bars, dots) so the system can apply glass and tinted/dark modes.
- Menu bar glyph: `MenuBarIcon.imageset` (SVG, template rendering, preserves vector). 18 pt.
- Wordmark: outlined "shush." (Inter ExtraBold, −4% tracking, coral period) for light and dark backgrounds, plus icon + wordmark lockups.

## 8. Milestones
| # | Scope | Done when |
|---|---|---|
| M0 | Project skeleton: menu bar agent, assets, settings stub, hotkey opens an empty panel | ⌥⌘A toggles a glass panel on the mouse's screen |
| M1 | Read-only mixer: list audio apps with icons, playing state, devices, filters, search, keyboard nav | Overlay matches `overlay.png` with live data |
| M2 | Volume + mute per app via taps | Music at 30% while Safari at 100%, no clicks or drift over 10 min |
| M3 | Routing per app + system sounds + master output, device disconnect fallback | Music on AirPods, Slack on speakers, survives AirPods reconnect |
| M4 | Tray popover, persistence, Settings, onboarding for the permission | Fresh install → permission → working in < 1 min |
| M5 | Polish: toasts, animations, accessibility pass, notarized build | VoiceOver can operate every control |

## 9. Accessibility
- Every control is a real button / slider / text field with a label ("Mute Music", "Music volume", "Output: MacBook Pro Speakers. Change output").
- Output picker = radio group; filters = toggle buttons with `aria-pressed` equivalent (`.isSelected` trait).
- Full keyboard operation (see §3.1). Respect Reduce Motion (no meter animation, instant picker) and Reduce Transparency (solid panel fill `#1c1c22`).
- Text contrast ≥ 4.5:1 on the glass at its most transparent; secondary text never below 70% white on dark glass.

## 10. Open questions
1. Name check: confirm "Shush" is free on the Mac App Store and as a trademark in target markets.
2. Now Playing metadata: worth a fragile private-framework path, or just window titles?
3. App Store later? Would require checking taps + aggregate devices inside the sandbox.
4. Volume > 100% boost: v1.1?
