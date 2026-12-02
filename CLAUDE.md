# CLAUDE.md — Shush

Shush is a macOS menu bar app for per-app volume, mute and output routing.
Read `SPEC.md` before any feature work. It is the product and technical source of truth.

**This repo is public.** No secrets or personal data in it.

## Where things are
- `SPEC.md`: features, behaviour rules, architecture, milestones (M0–M5).
- `design/tokens.json`: every color, radius, size, font and SF Symbol name used in the mocks.
- `mocks/*.html`: interactive mockups; `mocks/screenshots/` PNGs; `mocks/source/*.dc.html` design-canvas files. Read-only reference.
- `assets/`: final brand assets (app icon, menu bar glyph, wordmark). Don't redraw them; the asset catalog copies live in `app/Shush/Resources/Assets.xcassets`.
- `docs/manual-tests.md`: manual audio checks per milestone. `docs/design-kit.md`: the original design hand-off notes.

## Layout
```
app/project.yml          XcodeGen spec (Shush.xcodeproj is generated, never committed)
app/Config/              xcconfigs: Version, Sparkle public key, optional gitignored Signing
app/Shush/App            entry point, AppDelegate wiring, AppState (single source of truth), login item, Sparkle
app/Shush/Core           pure logic, no AppKit/SwiftUI/CoreAudio: models, AppGrouping, Mixer (tap plan, routing,
                         solo), MixerKeys (keyboard reducer), DevicePresentation, AudioSystem/TapFactory protocols
app/Shush/Audio          Core Audio: DeviceMonitor, ProcessMonitor, CoreAudioSystem, AppAudioController (tap +
                         aggregate + IOProc), CA throwing helpers
app/Shush/Audio/RealTime the IOProc in C (ShushRender.c) and the bridging header
app/Shush/Persistence    Preferences (UserDefaults, per-app prefs keyed by bundle ID)
app/Shush/UI             DesignSystem (tokens, glass, components), Overlay, Tray, Settings
app/Shush/Hotkeys        KeyboardShortcuts names
app/ShushTests           Swift Testing, not hosted: compiles Core, Persistence and AppState directly, with fakes
landing/                 static GitHub Pages site (no build, no third-party requests) + appcast.xml
```

## Stack
- Swift 6 (strict concurrency, default MainActor isolation; mark pure types `nonisolated`), SwiftUI first, AppKit for `NSPanel` and `NSStatusItem`.
- Minimum macOS 14.2 (Core Audio process taps). `.glassEffect()` behind `if #available(macOS 26, *)`, `NSVisualEffectView` before.
- Swift packages: `KeyboardShortcuts` and `Sparkle` only. Ask before adding anything else.
- Menu bar agent: `LSUIElement = YES`. Info.plist includes `NSAudioCaptureUsageDescription`.

## Commands
Always through `task` from the repo root; if a command is missing, add it to the right Taskfile.
- `task run`: build Debug and launch "Shush Dev" (own bundle id, own prefs and permission)
- `task verify`: the gate (format check, build, tests, landing check). Must pass before a change is done.
- `task fmt`: swift-format (2 spaces, 120 columns)
- `task app:logs`: stream os.Logger output

## Rules
- **Real-time audio code** (IOProc callbacks): no allocation, no locks, no Swift concurrency, no logging. Pass gain via an atomic. It lives in C in `Audio/RealTime/ShushRender.c` with a header comment that says so; keep it there.
- **Verify Core Audio APIs** against the SDK headers (`AudioHardwareTapping.h`, `CATapDescription.h`) before using a constant from SPEC.md. The spec names them from memory.
- Every Core Audio call checks its `OSStatus`; wrap it in a small `throws` helper and never ignore errors silently.
- Tear down taps and aggregate devices on app quit, on route change and when an app returns to default (100%, unmuted, default device). Leaked private aggregate devices must not survive a crash: name them with a `com.shush.` UID prefix and clean up stale ones on launch.
- UI must match the mocks: spacing, radii and colors from `design/tokens.json`. When a mock and the spec disagree, the spec wins. Ask if unsure.
- Coral (`#ff6b5e`) is a brand color only (icon, wordmark). Never use it for UI state.
- Accessibility is part of "done": labels on every icon-only button, full keyboard paths (SPEC §3.1), Reduce Motion and Reduce Transparency support.
- `Log.make`, never `print`. Local first: the only network code is Sparkle reading `landing/appcast.xml`.
- No polling while idle: Core Audio listeners drive refreshes; meters animate only while a panel is visible.
- UI copy: sentence case, no exclamation marks, verbs on buttons.
- Changes go through PRs to `main` (required checks: `app`, `landing`, `title`; squash merge, PR title = commit). PR titles are Conventional Commits (`feat(overlay): …`, `fix(audio): …`): git-cliff builds CHANGELOG, the release notes and the in-app update notes from them, so write `feat`/`fix`/`perf` titles as what a user notices.
- Releases: the owner runs `task release` locally (keychain holds the Developer ID cert, notary password and Sparkle key; no secrets on GitHub). It commits the version bump to `main`, tags `vX.Y.Z` and attaches `Shush.dmg` to the GitHub Release.

## Testing
- New logic goes in `Core/` with a test: grouping, persistence, device fallback, keyboard reducer, tap plan.
- Core Audio stays behind `AudioSystem` and `TapFactory`; `AppState` is tested with the fakes in `ShushTests/AppStateTests.swift`.
- Anything that needs real audio goes in `docs/manual-tests.md`.

## Don'ts
- Don't install a virtual audio driver (HAL plug-in). Taps make that unnecessary.
- Don't use private frameworks (MediaRemote, etc.) without asking first.
- Don't commit signing identities, notarization passwords or `.p8` keys.
