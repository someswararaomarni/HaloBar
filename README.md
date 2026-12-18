<div align="center">

# HaloBar

**Your earbuds' phone-app controls, in the Mac menu bar.**

Battery, noise control, EQ, touch controls, find my buds and Auto Switch for **Samsung Galaxy Buds, Realme / OnePlus / OPPO, Sony, Soundcore, Nothing / CMF, Huawei / Honor, Xiaomi / Redmi, JBL and Google Pixel Buds**, with early support for **Noise**.

<img src="docs/halobar.gif" width="340" alt="HaloBar panel with live 3D Galaxy Buds, battery and noise control">

```bash
brew tap someswararaomarni/tap
brew trust someswararaomarni/tap
brew install --cask someswararaomarni/tap/halobar
```

[Download](https://github.com/someswararaomarni/HaloBar/releases/latest) · macOS 14 or later · Free and open source

</div>

<table>
  <tr>
    <td align="center"><img src="docs/panel-light.png" width="250" alt="Sound tab in Light Mode"><br><sub>Noise control and listening settings</sub></td>
    <td align="center"><img src="docs/panel-controls.png" width="250" alt="Controls tab"><br><sub>Touch controls and Find My Earbuds</sub></td>
    <td align="center"><img src="docs/tour.png" width="330" alt="Welcome tour"><br><sub>Welcome tour and What's New</sub></td>
  </tr>
</table>

## Features
- Live 3D earbuds and case matched to your model and colour, or over-ear headphones with one battery for headsets; they spin while connected
- Brand themes, tuned for Light and Dark Mode: Galaxy violet (Samsung), crimson (OnePlus), teal (Realme / OPPO), graphite (Sony), sky blue (Soundcore), dotted black-and-white (Nothing), copper (Huawei), coral (Pixel), magenta (Xiaomi / Redmi), lime (JBL), electric blue (Noise). Or use your system accent colour
- Panel material: Frosted, Liquid Glass (macOS 26+) or Solid, with a Light / Dark / System override
- Battery for left, right and the case, with charging and in-ear status, and a forecast of when they'll run out
- **Connect pop-up:** a pill drops from the top of the screen when your buds connect, with the spinning 3D buds and battery rings
- **Living battery card:** an illustrated scene above the 3D buds: working at a desk or walking outside, with noise control blocking or letting in voices and wind, and charging scenes for the case. Or switch to **Thunder Myth**, a toy Norse thunder god shielding you from a frost giant
- Battery bars with a charging shimmer
- **Seasonal touches:** kites at Sankranti, colour at Holi, monsoon rain, Diwali diyas and fireworks, winter snow, Christmas lights and New Year confetti on the battery card
- **Sound themes:** Soft, Hero, Thunder, Cosmic or Arcade chimes for connect, disconnect, fully charged and low battery, synthesised in the app
- **Pairing pop-up:** spots supported buds in pairing mode nearby and walks you through pairing
- **Microphone choice:** keep the Mac's mic (full-quality music) or use the earbuds' mic
- **Loud volume warning:** a pop-up when the volume goes above your chosen limit, with a one-click Lower
- **Find by signal:** a live radar with warmer / colder while you search for a lost bud
- Noise control: Off, Noise Cancelling, Transparency, Adaptive, with ANC strength and ambient level where the model has them
- Equalizer presets, Voice Detect, sidetone, touch lock, seamless switching (Samsung)
- Touch controls: remap double tap, triple tap and touch & hold per side
- Find my earbuds (rings them), with left/right mute on Samsung
- Game mode, Hi-Res audio (affects your phone; Macs play AAC), dual-device connection and a Connected Devices list (Realme / OnePlus / OPPO)
- **Auto Switch to Mac:** connects your buds when something starts playing on the Mac and hands them back to your phone after a quiet period you choose (macOS 14.2+)
- Only the features your model has are shown
- One-click connect and disconnect, and switching between paired buds
- Battery % in the menu bar, low battery alerts, launch at login
- **Global keyboard shortcuts** (work in any app): ⌃⌥⌘N cycle noise control, ⌃⌥⌘A Noise Cancelling, ⌃⌥⌘T Transparency, ⌃⌥⌘C connect / disconnect, ⌃⌥⌘H open HaloBar, with an on-screen confirmation
- **Shortcuts app and Focus:** `halobar://` commands (`noise/anc`, `noise/ambient`, `noise/off`, `noise/cycle`, `connect`, `disconnect`, `game/on`, `find/on`, `open`) for the Shortcuts **Open URL** action; switch noise mode with a Focus through a Personal Automation
- **Battery history and health:** 24-hour and 7-day chart per bud, estimated playtime per charge, and a warning when one bud drains much faster than the other
- **Desktop and Notification Center widgets:** battery rings for left, right and the case (or one headset ring), noise mode and a 24-hour battery line
- **Send to Phone** (⌃⌥⌘P): disconnect the buds from the Mac in one click, then tap them on your phone; Auto Switch leaves them alone until you connect them to the Mac again. Handy where Auto Switch can't work (Galaxy Buds with a Mac)
- **Quick connect:** switch between all your paired buds from the right-click menu
- **Troubleshooter:** checks Bluetooth, pairing, connection and the control channel step by step, and offers the fix
- **Daily summary:** an evening note with your listening time and how much was with Noise Cancelling
- **Devices:** every Bluetooth device connected to this Mac with its battery (AirPods, Beats, Magic Keyboard, Mouse, Trackpad and other accessories)
- **Right-click menu** on the menu bar icon: battery, noise modes, connect / disconnect. Close the panel with ✕ or Esc
- **Smart battery alerts:** fully charged, and an evening reminder when the case is low
- **Make it yours:** your own accent colour per pair of buds, menu bar icon styles (earbuds, case, battery ring, percentage only), buds that fly out of the case when they connect, and 3D buds that tip over, slip into the case and glow while charging. Extra colours (Midnight, Rose Gold, Sunset, Aurora) and Matte, Chrome or Frosted surfaces
- **Welcome tour** for new installs, and a short **What's New** tour after each update
- **Report how your model works:** opens a pre-filled GitHub issue (no Bluetooth address included) to help verify more buds
- About window with version, supported brands, privacy notes and links
- Update notifications: a banner in the panel when a new release is out; one click updates through Homebrew, or downloads and installs it directly if you didn't use Homebrew
- Diagnostics log in the app and at `~/Library/Logs/HaloBar.log`

## Supported
| Brand | Models | What works | Status |
|---|---|---|---|
| Samsung | Galaxy Buds2, Buds2 Pro, Buds FE, Buds3, Buds3 FE, Buds3 Pro, Buds4, Buds4 Pro | Full: battery, noise control, EQ, touch, find, per-model features | From GalaxyBudsClient's specs; not yet tested on real buds |
| Realme / OnePlus / OPPO | Buds Air 5 Pro / 6 / 7 / 8, T-series, OnePlus Buds, Nord Buds, OPPO Enco | Full: features detected from the buds | Air 8 verified on a real device |
| Sony | WH-1000XM3–XM6, WF-1000XM3–XM5, WF-C500, WF-C700N, LinkBuds, LinkBuds S | Battery, noise control, ambient level, EQ presets, Speak-to-Chat | From Gadgetbridge; untested |
| Soundcore | Liberty, Life, Space and Note models | Battery, firmware, noise control on ANC models (no EQ yet) | From OpenSCQ30; untested |
| Nothing / CMF | Ear (1), Ear (2), Ear (a), Ear (stick), CMF Buds 2, Buds Pro 2, Buds 2 Plus | Battery, noise control with strengths, EQ (CMF), low latency, find | From Gadgetbridge; untested |
| Huawei / Honor | FreeBuds, FreeClip, FreeLace, Honor Earbuds | Battery, noise control with strengths, awareness | From OpenFreebuds; untested |
| Xiaomi / Redmi | Redmi Buds 5C, 4–6 Pro and others, Xiaomi Buds | Battery, noise control with Light / Balanced / Deep, Transparency, EQ presets, find, firmware (after the challenge–response handshake) | Redmi Buds 5C verified on a real device |
| JBL | Tune 770NC and other Airoha-based JBL models | Battery, chip info; noise control (Noise Cancelling, Ambient Aware, Off), EQ slot, Video mode, VoiceAware, volume limiter, auto power off where the headset reports them | Tune 770NC verified on a real device |
| Google | Pixel Buds A-Series, Pro, Pro 2, 2a | Battery only (noise control needs your Google account key) | Fast Pair standard; untested |
| Noise | Buds VS102 Plus and others | Connection, switching, Auto Switch, diagnostics | Early support |

Not supported yet: Galaxy Buds (2019), Buds+, Buds Live and Buds Pro (2021) (older protocol).

Samsung's own Auto Switch only works between Galaxy devices on one Samsung account and can't include a Mac; HaloBar's Auto Switch to Mac is its own version.

## Install
```bash
brew tap someswararaomarni/tap
brew trust someswararaomarni/tap
brew install --cask someswararaomarni/tap/halobar
```
Update with `brew upgrade --cask halobar`.
Local install without GitHub: `scripts/install-local.sh`

## Build
- `scripts/test.sh` runs the unit tests (it points swift-testing at its plugin when only the Command Line Tools are installed).
- `scripts/build.sh` builds a universal `dist/HaloBar.app`.
- `VERSION=1.8.1 GITHUB_REPO=you/HaloBar scripts/package.sh` creates the release zip and `Casks/halobar.rb`.
- `open -n dist/HaloBar.app --args --preview samsung --frames <dir>` then `swift scripts/make-gif.swift <dir> docs/halobar.gif 340 0.1 0.465` rebuilds the README GIF.
- `open -n dist/HaloBar.app --args --preview samsung` opens the UI with demo data. Add `realme`, `dark`, `--model "Galaxy Buds FE"` or `basic` to try other looks and models.

## Publishing to Homebrew
1. Push this repo to GitHub. Create release `v1.8.1` and attach `dist/HaloBar-1.8.1.zip`.
2. Copy `Casks/halobar.rb` into the `Casks/` folder of the `homebrew-tap` repo.
3. Anyone can then run `brew install --cask someswararaomarni/tap/halobar`.

MIT licensed. Not affiliated with any of the brands above.
