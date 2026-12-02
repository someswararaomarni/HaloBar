# BudsBar

A macOS menu bar app for **Samsung Galaxy Buds** and **Realme / OnePlus / OPPO** earbuds. It gives you the phone-app controls on your Mac.

## Features
- Live 3D earbuds and case matched to your model and colour; they spin while connected
- Native macOS design: Control Center–style panel, system accent colour, full Light and Dark Mode
- Battery for left, right and the case, with charging and in-ear status
- Noise control: Off, Noise Cancelling, Ambient, Adaptive, with ANC strength and ambient level
- Equalizer presets (Samsung)
- Touch controls: remap double tap, triple tap and touch & hold per side, plus touch lock
- Find my earbuds (rings them), with left/right mute (Samsung)
- Game mode, Hi-Res audio, dual-device connection (Realme), voice detect, sidetone, seamless switching (Samsung)
- One-click connect and disconnect, and switching between paired buds
- Battery % in the menu bar, low battery alerts, launch at login
- Diagnostics log in the app and at `~/Library/Logs/BudsBar.log`

## Supported
| Brand | Models | Status |
|---|---|---|
| Samsung | Galaxy Buds2, Buds2 Pro, Buds FE, Buds3, Buds3 Pro, Buds4, Buds4 Pro | Protocol from GalaxyBudsClient; Buds4 layout partly guessed |
| Realme / OnePlus / OPPO | Buds Air 6/7/8, T-series, OnePlus Buds, Enco | Protocol from Gadgetbridge; Air 8 verified on a real device (reading settings) |

## Install
```bash
brew tap someswararaomarni/tap
brew trust someswararaomarni/tap
brew install --cask someswararaomarni/tap/budsbar
```
Update with `brew upgrade --cask budsbar`.
Local install without GitHub: `scripts/install-local.sh`

## Build
- `swift test` runs the protocol unit tests.
- `scripts/build.sh` builds a universal `dist/BudsBar.app`.
- `VERSION=1.0.0 GITHUB_REPO=you/BudsBar scripts/package.sh` creates the release zip and `Casks/budsbar.rb`.
- `open -n dist/BudsBar.app --args --preview samsung` opens the UI with demo data.

## Publishing to Homebrew
1. Push this repo to GitHub. Create release `v1.0.0` and attach `dist/BudsBar-1.0.0.zip`.
2. Create a repo named `homebrew-tap` and copy `Casks/budsbar.rb` into its `Casks/` folder.
3. Anyone can then run `brew install --cask someswararaomarni/tap/budsbar`.

MIT licensed. Not affiliated with Samsung, Realme, OnePlus or OPPO.
