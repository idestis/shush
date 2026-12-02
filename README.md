# Shush

<p align="center">
  <img alt="Shush's Quick Mixer: Music, Safari, Slack, Simulator, Podcasts and System Sounds, each with a level meter, an output device, a volume and a mute button. Music is expanded with an output picker and a volume slider." src=".github/assets/mixer.png" width="820">
</p>

<p align="center">
  <a href="https://idestis.github.io/shush/"><b>Website</b></a> ·
  <a href="https://github.com/idestis/shush/releases/latest/download/Shush.dmg"><b>Download for Mac</b></a> ·
  <a href="https://github.com/idestis/shush/releases">Releases</a>
</p>

**Tell any app to hush.** macOS has no volume mixer. Shush is a small menu bar app that gives every app its own volume, mute button and output device.

- **Quick Mixer.** Press ⌥⌘A, type two letters of an app's name, then ← → for volume, ⌥M to mute, ⌥S to solo, ⌥D or ⌥1–⌥9 to pick an output.
- **Per-app output.** Music on your AirPods, Slack on the speakers. If the AirPods disconnect, Music moves to the default output and comes back when they return.
- **Menu bar tray.** Main output and volume, every app playing with its own slider, and where system sounds go.
- **Remembers.** Volume, mute and output are kept per app and applied again whenever it plays.
- **No driver.** Built on macOS's own Core Audio process taps. Apps you haven't changed are never touched.
- **Local first.** No account, no analytics. The only network request is the optional update check.

Free and open source under the [MIT licence](LICENSE). macOS 14.2 or later.

## Permissions

Shush needs **System Audio Recording** (System Settings › Privacy & Security › Screen & System Audio Recording). To change an app's volume or output, Shush taps that app's audio, silences its own output, and plays the tap again at your volume on your chosen device. Nothing is recorded, saved or sent anywhere. While Shush controls an app, macOS may show its recording indicator.

Taps exist only for apps you've changed: put an app back to 100%, unmuted, on the default output, and Shush lets go of it. Quitting Shush removes every tap.

Good to know: a controlled app plays as a stereo mixdown, so Dolby Atmos or spatial audio is folded to stereo while Shush controls that app.

## Develop

Needs Xcode 26 or later and `brew install go-task xcodegen create-dmg git-cliff gh`.

```sh
task run        # build Debug and launch "Shush Dev"
task verify     # format check, build, tests, landing check
task --list     # everything else
```

`app/Shush.xcodeproj` is generated from `app/project.yml`; edit that, never the project. Builds are ad-hoc signed by default. To keep the System Audio Recording permission across rebuilds, put your `TEAM_ID` in `.env` (see `.env.example`) and run `task app:signing:setup`.

- [SPEC.md](SPEC.md): product and technical spec.
- [design/tokens.json](design/tokens.json) and [mocks/](mocks/): the visual source of truth. [docs/design-kit.md](docs/design-kit.md) describes the kit.
- [docs/manual-tests.md](docs/manual-tests.md): the audio checks to run before each release.

## Releasing

Releases are notarized DMGs on GitHub Releases. Sparkle reads the appcast from GitHub Pages (`landing/appcast.xml`). One-time setup:

1. A Developer ID Application certificate in your login keychain, and `TEAM_ID` in `.env`.
2. `task app:notary:setup`: stores notarization credentials in the keychain.
3. `task app:sparkle:keys`: creates the EdDSA key in the keychain and writes the public key to `app/Config/Sparkle.xcconfig`. Commit that file.
4. In the repo settings, set Pages to deploy from GitHub Actions.

Then `task app:bump:preview` to see the next version, and `task release` (or `task release -- 0.2.0`).

## Support Ukraine

Shush is made by a Ukrainian developer. If it saves you time, please consider donating to [United24](https://u24.gov.ua/).

## Credits

Made by [Dmytro Shamenko](https://www.linkedin.com/in/dmytroshamenko/). If Shush is useful to you, you can [support its development on Ko-fi](https://ko-fi.com/dmytroshamenko).
