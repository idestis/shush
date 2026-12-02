# Manual tests

Run before every release with the Debug build (`task run`, "Shush Dev"). Taps need real audio, so these can't be unit tests.

Setup: Music and Safari installed, a second output (AirPods or any Bluetooth/USB device), System Audio Recording granted to Shush Dev.

## Overlay and keyboard (M0, M1)
1. Press ⌥⌘A on each screen: the panel opens on the screen with the pointer, 118 pt below the top, over a full-screen app too.
2. Type "mu": only Music is listed. ↑ ↓ move the selection; Esc clears the search, Esc again closes.
3. Click outside the panel: it closes. ⌥⌘A twice: opens and closes.
4. Filter chips: Playing, Muted and per-device chips show the right counts.

## Volume and mute (M2)
1. Play Music and a YouTube video in Safari. Select Music, ← six times: Music at 70%, Safari unchanged.
2. Drag Music to 30%. Listen for 10 minutes: no clicks, no drift against the video.
3. ⌥M on Safari: Safari silent, row dimmed, "Muted" shown. ⌥M again: back.
4. ⌥S on Music: everything else mutes. ⌘Z restores the previous mutes.
5. Set Music back to 100%: `log stream --predicate 'subsystem == "io.github.idestis.shush"'` shows no tap for Music.

## Routing (M3)
1. ⌥D on Music, pick AirPods (or ⌥2): Music plays on AirPods, Safari stays on the speakers. A notification says "Music → AirPods".
2. Disconnect the AirPods: Music moves to the speakers with a notification "AirPods disconnected — Music moved to MacBook Pro".
3. Reconnect: Music goes back to the AirPods.
4. Footer "System sounds → …": click it, then play an alert (e.g. ⌘-click a disabled control): it plays on the chosen device.
5. Tray: change the main output and the master volume; Control Center's sound menu follows.

## Tray, persistence, settings (M4)
1. Click the menu bar glyph: tray under it. Badge click cycles devices, right-click lists them.
2. Quit and relaunch Shush with Music at 30% on AirPods: playing Music again applies both.
3. Settings › Apps lists Music; Forget returns it to default.
4. Settings › Devices: rename AirPods to "Max", hide an HDMI display, reorder; ⌥1…⌥9 follow the order.
5. Fresh install (`defaults delete io.github.idestis.shush.debug`, `tccutil reset AudioCapture io.github.idestis.shush.debug`): Settings opens on Permissions; "Ask for access" shows the macOS prompt; changing an app's volume works within a minute.

## Accessibility and motion (M5)
1. VoiceOver: every button has a label ("Mute Music", "Output: MacBook Pro Speakers. Change output"); sliders adjust with VO-arrows.
2. Reduce Motion: meters are still, picker and notifications appear without animation.
3. Reduce Transparency: panels use the solid #1c1c22 fill.

## Teardown
1. With two apps controlled, quit Shush from the tray menu: both play normally again at once.
2. `kill -9` Shush while controlling an app: audio returns to normal (private taps die with the process); relaunch logs no stale aggregates, or removes them.
