# Shush — design kit

**Shush** is a macOS menu bar app that gives every app its own volume, mute button and output device.
Press **⌥⌘A**, type two letters of an app's name, and hush it, or send it to your headphones.

This kit is the hand-off from design to code. It contains everything needed to start building in Claude Code.

![Quick Mixer overlay](mocks/screenshots/overlay-output-picker.png)

## What's inside

```
shush-kit/
├─ README.md            this file
├─ SPEC.md              product + technical spec (features, behaviour, architecture, milestones)
├─ CLAUDE.md            instructions for Claude Code working in this repo
├─ design/
│  └─ tokens.json       colors, glass, radii, sizes, type, SF Symbol names
├─ assets/
│  ├─ app-icon/
│  │  ├─ AppIcon.appiconset/      drop into Assets.xcassets (16–1024 px, Contents.json included)
│  │  ├─ icon-composer-layers/    background / bars / dots SVGs for macOS 26 Icon Composer
│  │  ├─ shush-icon-macos-1024.svg  master on Apple's macOS icon grid (824 px tile, shadow)
│  │  ├─ shush-icon-tile.svg        full-bleed tile for web, docs, social
│  │  └─ png/                       16, 32, 64, 128, 256, 512, 1024 px exports
│  ├─ menubar/
│  │  ├─ MenuBarIcon.imageset/    template SVG for Xcode (renders black/white automatically)
│  │  └─ shush-menubar-template(.svg, @1x/@2x/@3x .png)
│  └─ wordmark/
│     ├─ shush-wordmark-on-dark / on-light / mono-black / mono-white .svg (outlined, no font needed)
│     └─ shush-lockup-on-dark / on-light .svg (+ @2x .png)
└─ mocks/
   ├─ overlay.html      Quick Mixer overlay (interactive)
   ├─ tray.html         menu bar tray popover (interactive)
   ├─ logo-board.html   icon concepts, wordmark, small sizes, menu bar glyph options
   ├─ icon-colors.html  the five color finishes, previewed in a Dock
   ├─ dc-lite.js        tiny runtime that makes the mocks work standalone
   ├─ screenshots/      PNG of each mock at 2x
   └─ source/           original design-canvas files (.dc.html + canvas.json)
```

## Brand at a glance

| | |
|---|---|
| App icon | Midnight glass tile (`#2c2c35 → #060608`), three rising white bars, two coral dots fading out |
| Menu bar | Same rhythm as a one-color template glyph: bars rising, dots fading |
| Wordmark | "shush." in Inter ExtraBold, −4% tracking, coral period |
| Coral | `#ff6b5e`, brand only, never UI state |

![Lockup](assets/wordmark/shush-lockup-on-dark@2x.png)

## Using the mocks
Open any file in `mocks/` in a browser, no server needed. They're clickable:
- **overlay.html**: type in the search, ↑↓ to select, ←→ volume, ⌥M mute, ⌥S solo, ⌥D output picker, ⌥1–4 route.
- **tray.html**: sliders, mute buttons, click a device badge to cycle outputs.

Fonts load from Google Fonts when online and fall back to the system font when offline.


## Using the assets in Xcode
1. Copy `assets/app-icon/AppIcon.appiconset` and `assets/menubar/MenuBarIcon.imageset` into `Shush/Resources/Assets.xcassets/`.
2. Status item: `NSImage(named: "MenuBarIcon")`, which is already a template image.
3. On macOS 26+, build the icon in Icon Composer from `icon-composer-layers/` (background → bars → dots) to get system glass, dark and tinted variants.

## Starting in Claude Code
```bash
mkdir shush && cd shush && git init
# copy the contents of this kit into the repo root
claude
```
Then ask: *"Read CLAUDE.md and SPEC.md, then build milestone M0."*
