# BudsBar

A macOS menu bar app for **Samsung Galaxy Buds** and **Realme / OnePlus / OPPO** earbuds. It gives you the phone-app controls on your Mac.

## Features
- Live 3D earbuds and case matched to your model and colour; they spin while connected
- Brand themes: Galaxy violet for Samsung, crimson for OnePlus, teal for Realme and OPPO, tuned for Light and Dark Mode (or use your system accent colour)
- Panel material: Frosted, Liquid Glass (macOS 26+) or Solid, with a Light / Dark / System override
- Battery for left, right and the case, with charging and in-ear status
- Noise control: Off, Noise Cancelling, Transparency, Adaptive, with ANC strength and ambient level where the model has them
- Equalizer presets, Voice Detect, sidetone, touch lock, seamless switching (Samsung)
- Touch controls: remap double tap, triple tap and touch & hold per side
- Find my earbuds (rings them), with left/right mute on Samsung
- Game mode, Hi-Res audio (affects your phone; Macs play AAC), dual-device connection and a Connected Devices list (Realme / OnePlus / OPPO)
- **Auto Switch to Mac:** connects your buds when something starts playing on the Mac and hands them back to your phone after a quiet period you choose (macOS 14.2+)
- Only the features your model has are shown
- One-click connect and disconnect, and switching between paired buds
- Battery % in the menu bar, low battery alerts, launch at login
- Diagnostics log in the app and at `~/Library/Logs/BudsBar.log`

## Supported
| Brand | Models | Status |
|---|---|---|
| Samsung | Galaxy Buds2, Buds2 Pro, Buds FE, Buds3, Buds3 FE, Buds3 Pro, Buds4, Buds4 Pro | Per-model features from GalaxyBudsClient's specs; not yet tested on real buds |
| Realme / OnePlus / OPPO | Buds Air 5 Pro / 6 / 7 / 8, Buds T-series, OnePlus Buds, Nord Buds, OPPO Enco | Features detected from the buds on connect; Air 8 verified on a real device |

Not supported: Galaxy Buds (2019), Buds+, Buds Live and Buds Pro (2021), which use an older protocol.

Samsung's own Auto Switch only works between Galaxy devices on one Samsung account and can't include a Mac; BudsBar's Auto Switch to Mac is its own version.

## Install
```bash
brew tap someswararaomarni/tap
brew trust someswararaomarni/tap
brew install --cask someswararaomarni/tap/budsbar
```
Update with `brew upgrade --cask budsbar`.
Local install without GitHub: `scripts/install-local.sh`

## Build
- `scripts/test.sh` runs the unit tests (it points swift-testing at its plugin when only the Command Line Tools are installed).
- `scripts/build.sh` builds a universal `dist/BudsBar.app`.
- `VERSION=1.3.0 GITHUB_REPO=you/BudsBar scripts/package.sh` creates the release zip and `Casks/budsbar.rb`.
- `open -n dist/BudsBar.app --args --preview samsung` opens the UI with demo data. Add `realme`, `dark`, `--model "Galaxy Buds FE"` or `basic` to try other looks and models.

## Publishing to Homebrew
1. Push this repo to GitHub. Create release `v1.3.0` and attach `dist/BudsBar-1.3.0.zip`.
2. Copy `Casks/budsbar.rb` into the `Casks/` folder of the `homebrew-tap` repo.
3. Anyone can then run `brew install --cask someswararaomarni/tap/budsbar`.

MIT licensed. Not affiliated with Samsung, Realme, OnePlus or OPPO.
