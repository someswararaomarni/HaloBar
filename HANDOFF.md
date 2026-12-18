# HaloBar: handoff

This is for an AI coding agent (or a person) taking this repo over cold. Read it first, then README.md.
It was written at `f9246b5` on `main` (on top of tag `v1.8.0` / `e3be829`); Section 7 covers the later, unreleased changes. Where something couldn't be confirmed from the code alone, it says so.

> Naming: the app is **HaloBar**. It was called **BudsBar** until 2 Dec 2026 (commit `0d12681`). The GitHub repo is `someswararaomarni/HaloBar` (the code's `Updater.repo`); GitHub URLs are case-insensitive, so `.../Halobar` works too.

---

## 1. What the app is

HaloBar is a macOS **menu bar app** that gives non-Apple earbuds and headphones the controls their phone apps have: battery for left / right / case, noise control, EQ, touch controls, find my buds, Auto Switch to Mac and more. It talks to the buds directly over **Bluetooth Classic RFCOMM**, speaking each brand's own control protocol.

Supported brands (README "Supported" table has models and status): Samsung Galaxy Buds2 and newer, Realme / OnePlus / OPPO, Sony, Soundcore, Nothing / CMF, Huawei / Honor, Xiaomi / Redmi, JBL (Airoha-based), Google Pixel Buds (battery only), and Noise (connection only).

Main surfaces: a drop-down panel from the menu bar icon (tabs Sound / Controls / Device), a right-click quick menu, a "connect" pop-up pill, pairing and loud-volume pop-ups, desktop / Notification Center widgets, global keyboard shortcuts, `halobar://` URL commands, a welcome tour and What's New, a troubleshooter and an About window.

Distribution: GitHub Releases (zip) and a Homebrew cask in a **separate tap repo** (`someswararaomarni/homebrew-tap`, not part of this repo and not read for this doc). The app checks GitHub Releases itself and updates through Homebrew or by swapping the app in place.

## 2. Tech stack and requirements

| | |
|---|---|
| Language | Swift (swift-tools-version 5.10) |
| Package | **Swift Package Manager**, one `executableTarget` `HaloBar` + test target `HaloBarTests`. **No Xcode project** |
| UI | SwiftUI views hosted in AppKit (`NSStatusItem`, custom `NSPanel`). Pure AppKit entry point, no SwiftUI `App` scene |
| Frameworks | IOBluetooth (RFCOMM, SDP), CoreBluetooth (Fast Pair advertisements in `PairAssistant`), CoreAudio (Auto Switch, mic and volume), ServiceManagement (launch at login), UserNotifications, WidgetKit, Carbon (hot keys) |
| Widget | `Widget/HaloBarWidget.swift`, compiled separately with `swiftc` in build.sh (SwiftPM can't make `.appex`), sandboxed |
| Tests | **swift-testing** (`import Testing`), 46 `@Test`s in `Tests/HaloBarTests/ProtocolTests.swift` |
| Minimum OS | macOS 14 (`platforms: [.macOS(.v14)]`, `LSMinimumSystemVersion 14.0`). Auto Switch needs 14.2+; Liquid Glass panel needs macOS 26 (falls back to Frosted) |
| Toolchain | Builds with the **Command Line Tools alone**; full Xcode isn't needed. Exact Swift/Xcode version isn't pinned beyond tools 5.10 |
| Architectures | Universal (arm64 + x86_64) |
| Signing | Ad-hoc (`codesign --sign -`). Not notarized; the cask's postflight clears quarantine |
| CI | **None** |
| Bundle ids | App `app.halobar.HaloBar`, widget `app.halobar.HaloBar.Widget`. URL scheme `halobar` |
| License | MIT |

## 3. Build, test and run

```bash
scripts/test.sh                              # unit tests (points swift-testing at its plugin when only the CLT are installed)
VERSION=1.8.0 scripts/build.sh               # universal dist/HaloBar.app (app + widget), ad-hoc signed
open -n dist/HaloBar.app --args --preview samsung   # UI with demo data, no buds needed
```

- **Always pass `VERSION`.** `build.sh`, `package.sh` and `install-local.sh` default to `1.0.0`, which ends up in `CFBundleShortVersionString`. A build without it will look old to the Updater and the What's New logic.
- `build.sh` also generates `Resources/AppIcon.icns` with `scripts/make-icon.swift` if it's missing (it's committed, so normally not).
- The Info.plist is **written inline by build.sh** (heredoc). New Info.plist keys go there.
- `scripts/install-local.sh` installs through a local Homebrew tap from this checkout (no GitHub).
- Logs: `~/Library/Logs/HaloBar.log` (also shown in the app).

### Command-line switches (handy for UI work and protocol research)

Handled at launch from `HaloBarMain.main` (`PreviewWindow`, `Probe`, `ChannelProbe`, `RaceProbe`, `ToyFrames`, `Tour`):

| Switch | Effect |
|---|---|
| `--preview samsung\|realme\|… [dark\|light\|basic] [--model "Galaxy Buds FE"]` | Opens the panel in a normal window with demo data. More: `--wear`, `--charging-left`, `--charging-right`, `--case-idle`, `--mode <off\|anc\|ambient\|adaptive>` |
| `--frames <dir>`, `--snapshot <file>`, `--toast-frames <dir>`, `--tour-snapshot <dir>` | Render frames / screenshots (README GIF: `swift scripts/make-gif.swift <dir> docs/halobar.gif 340 0.1 0.465`) |
| `--pair-toast …`, `--volume-toast …`, `--export-sounds <dir>` | Show a pop-up / export the synthesised sounds |
| `--probe <file>` | Write every SDP service of the paired buds to a file |
| `--audio-probe <file>` | Audio probe (Probe.swift) |
| `--probe-channels <file> <ch,ch,…>` | Try RFCOMM channels on OPPO-family buds with a battery request. **Never list firmware-update channels** |
| `--race-probe <file> <name filter> <channel>` | Read-only Airoha RACE queries (battery, build version) for unsupported Airoha buds |

## 4. Releasing (owner's Mac)

1. Bump the version in the What's New list (`Tour.swift`, entries like `("1.8.0", [...])`) and README as needed.
2. `VERSION=x.y.z GITHUB_REPO=someswararaomarni/HaloBar scripts/package.sh` → `dist/HaloBar-x.y.z.zip` and `Casks/halobar.rb` (from `Casks/halobar.rb.template`; the generated cask is gitignored).
3. Tag `vx.y.z`, push, create the GitHub release and attach the zip (done by hand or with `gh`; there's no release script).
4. Copy `Casks/halobar.rb` into `Casks/` of the `homebrew-tap` repo and push.

`Updater` reads `https://api.github.com/repos/someswararaomarni/HaloBar/releases/latest` and compares versions, so publishing the release is what makes installed copies offer the update. Check with the owner before releasing; it reaches real users.

`Casks/budsbar.rb` is a leftover from the BudsBar name (version 1.4.0). It isn't used by the scripts.

## 5. Project structure

```
Sources/HaloBar/
  App/         entry point, status bar + panel, commands, hot keys, tour, updater, troubleshooter, sounds, probes
  Bluetooth/   device discovery, RFCOMM session, Auto Switch, mic routing, volume guard, pairing, other Mac devices
  Drivers/     one file per wire protocol (BudsDriver protocol + 10 drivers + Redmi auth)
  Models/      BudsState (live state), BatteryHistory
  Views/       panel tabs, 3D buds, scenes, theme, components, toasts, radar, charts
Widget/        WidgetKit extension source + sandbox entitlements
Tests/         ProtocolTests.swift (framing/parsing tests with a fake transport)
Resources/     AppIcon.icns
Casks/         cask template (+ old budsbar.rb)
scripts/       build, package, install-local, test, make-icon, make-gif, frames-to-video
docs/          README images and GIF
```

### Key files

| File | What it holds |
|---|---|
| `App/HaloBarApp.swift` | `@main HaloBarMain`: accessory app, disables automatic/sudden termination, imports BudsBar settings once (`SettingsMigration`), launches preview/probe modes; `LaunchAtLogin` |
| `App/StatusBarController.swift` | `AppDelegate` (launch, `halobar://` URL handling, reopen), `StatusBarController` (menu bar icon and label styles, panel open/close, right-click menu), `MenuPanel` (the drop-down `NSPanel`), panel sizing |
| `App/Commands.swift` | Actions shared by hot keys, `halobar://` URLs and widgets (`open`, `noise/cycle\|off\|anc\|ambient\|adaptive`, `connect`, `disconnect`, `game/on`, `find/on`…), plus the on-screen `HUD` |
| `App/HotKeys.swift` | Carbon global shortcuts (⌃⌥⌘N/A/T/C/H/P) |
| `App/Updater.swift` | GitHub Releases check; update via `brew upgrade` if installed by Homebrew, else download the zip and swap the app |
| `App/Tour.swift` | Welcome tour and What's New pages per version |
| `App/Troubleshooter.swift` | Step-by-step checks from Mac Bluetooth to the buds' control channel |
| `App/SoundThemes.swift` | Event chimes synthesised in code |
| `App/ModelReport.swift` | Opens a pre-filled GitHub issue for a model (no Bluetooth address) |
| `Bluetooth/DeviceManager.swift` | Paired/connected buds, picks the driver for a device **by its Bluetooth name**, keeps one session running, retries after launch |
| `Bluetooth/BudsSession.swift` | One RFCOMM connection: tries the driver's `preferredServiceNames`, then `serviceUUIDs`, then `fixedChannels`; implements `BudsTransport`; `LogFile` |
| `Bluetooth/AutoSwitch.swift` | `AudioActivity` (CoreAudio process objects, 14.2+) and `AutoSwitcher` (connect when the Mac plays, hand back after a quiet period) |
| `Bluetooth/MicRouter.swift`, `VolumeGuard.swift`, `PairAssistant.swift`, `MacDevices.swift` | Keep the Mac mic as input; loud-volume warning; Fast Pair pairing pop-up; batteries of other Bluetooth devices |
| `Drivers/BudsDriver.swift` | The `BudsDriver` protocol (capabilities, service UUIDs, `receive`, setters) and `BudsTransport` |
| `Drivers/*Driver.swift` | Samsung, Oppo (Realme/OnePlus/OPPO), Sony, Soundcore, Nothing, Huawei, Pixel, Redmi (+ `RedmiAuth` challenge–response), JBL (Airoha RACE), Noise. Each file's header comment documents the frame format and where the protocol came from |
| `Models/BudsState.swift` | `BudsFamily`, `NoiseMode`, `WearState`, gestures, features, and the `@Observable` `BudsState` |
| `Models/BatteryHistory.swift` | Per-device battery log (14 days), health estimate, writes `~/Library/Application Support/HaloBar/widget.json` for the widget |
| `Views/PopoverView.swift`, `Tabs.swift` | Panel layout, header and hero; Sound, Controls and Device tabs |
| `Views/Buds3D.swift` | 3D buds and case look per brand/model, finishes and surfaces |
| `Views/NoiseScene.swift`, `SeasonScene.swift`, `ToyBattle.swift` | Battery-card scenes, seasonal overlays, "Thunder Myth" scene |
| `Views/Theme.swift` | Brand palettes, glass style, appearance override |
| `Views/ConnectToast.swift`, `RadarView.swift`, `BatteryHistoryView.swift`, `DevicesView.swift`, `Components.swift` | Connect pop-up, find-by-signal radar, battery chart and shortcuts module, devices list, shared controls |

## 6. Architecture and data flow

1. `HaloBarMain.main` → `AppDelegate` → `StatusBarController` creates the status item and the panel.
2. `DeviceManager` watches IOBluetooth paired / connected devices. For a connected device it chooses a driver from the name, **in this order**: Oppo, Sony, Soundcore, Nothing, Huawei, Pixel, Redmi, JBL, Noise, Samsung (`DeviceManager.swift` ~line 84). Order matters when names overlap.
3. `BudsSession` opens the RFCOMM channel and passes bytes to the driver's `receive`. The driver parses frames and updates its `BudsState` (`@Observable`); it writes requests through `transport.write`. Drivers are called on the main thread.
4. SwiftUI views read the state; user actions call the driver's setters (`setNoiseMode`, `setEqualizer`, `setGesture`, `setToggle`…). Only features in the driver's `capabilities` are shown.
5. `Commands` is the single place for actions from hot keys, URLs and widgets.
6. `BatteryHistory` logs levels and writes `widget.json`; the sandboxed widget reads it through a read-only file exception (`Widget/Widget.entitlements`) and opens `halobar://open` when clicked.
7. Settings are `UserDefaults` (`app.halobar.HaloBar`), migrated once from `app.budsbar.BudsBar`.

Network: only GitHub (release check, model-report issue link). Everything else is local Bluetooth / CoreAudio.

### Adding a brand or model

Implement `BudsDriver` in `Drivers/` (with a `matches(name)` or `Model.detect(name)`), add a `BudsFamily` case, register it in `DeviceManager`'s driver factory in the right order, add its palette in `Theme.swift` and its look in `Buds3D.swift`, and add framing tests in `ProtocolTests.swift` using `CaptureTransport`. Document the frame format and the source of the protocol in the file's header comment, like the existing drivers.

## 7. Current state

- **Latest release: 1.8.0** (tag `v1.8.0` = `e3be829`, 5 Dec 2026; `HEAD` is `f9246b5` adding `HANDOFF.md`).
- History: 75 commits from 2 to 5 Dec 2026. The last releases added sound themes, seasonal scenes, pairing pop-up, loud-volume warning, mic choice, troubleshooter, radar, widgets, battery history, global shortcuts and URL commands.
- **Committed after 1.8.0, not released (16 to 18 Dec 2026)**, 48 tests passing:
  - `SamsungDriver.swift`: `Model.detect(_:)` accepts personalized names without "Galaxy" (e.g. `"SomeswaraRao's Buds4 Pro"`); `preferredServiceNames = ["GEARMANAGER", "SAMSUNGDEVICE"]` (RFCOMM 27/28 on the Buds4 Pro).
  - `DeviceManager.refresh()`: one entry per Bluetooth address, preferring the connected one.
  - `BluetoothLink.swift`: on macOS 27.3 `IOBluetoothDevice.isConnected()` stayed false for connected Buds4 Pro, with no connect notification, although RFCOMM opened normally. Buds now also count as connected when CoreAudio has a Bluetooth device with their address. Use `BluetoothLink.isConnected(_:)`, not `isConnected()`, in app code. `DeviceManager.syncWithAudio()` follows audio devices coming and going.
  - Send to Phone: the Mac can only disconnect, so the message tells the user to tap the buds on the phone. `PhoneHold` (`AutoSwitch.swift`, saved as `sentToPhone`) stops Auto Switch pulling them back until they're connected to the Mac again. Confirmed by the user with Buds4 Pro and a Samsung phone.
  - Diagnostics in `Probe.swift`: `--probe-list <file>` (paired devices as HaloBar sees them) and `--probe-link <file> <name> <channel>` (opens the link and one RFCOMM channel).
- **Build & deployment links untouched**: `Package.swift`, `scripts/build.sh`, `scripts/package.sh`, `scripts/install-local.sh`, `Casks/`, bundle IDs (`app.halobar.HaloBar`, `app.halobar.HaloBar.Widget`), URL scheme (`halobar`), and `Updater.repo` (`someswararaomarni/HaloBar`) were not modified.

### Verification status (from README)

- **Verified on real devices**: Realme Buds Air 8, Redmi Buds 5C, JBL Tune 770NC.
- **Written from protocol docs, not tested on real buds**: Samsung (from GalaxyBudsClient), Sony and Nothing (Gadgetbridge), Soundcore (OpenSCQ30), Huawei (OpenFreebuds), Pixel (Fast Pair). `ModelReport` exists so users can report what works.

### Known gaps and limits

- **Pixel Buds**: battery only; noise control needs the user's Google account key.
- **Soundcore**: no EQ yet.
- **Noise**: protocol undocumented; only connection, switching, Auto Switch and a diagnostics report.
- **Older Galaxy Buds** (2019, Buds+, Buds Live, Buds Pro 2021) use an older protocol and aren't supported.
- **Pairing pop-up** hands the actual pairing to Bluetooth settings because macOS blocks app-side search (commit `04f5148`).
- **Auto Switch** with Galaxy Buds can't be fully automatic; "Send to Phone" exists for that case.
- **Not notarized**; ad-hoc signed.
- No `TODO`/`FIXME` comments in the code and no backlog file. Ideas and known issues beyond the README aren't written down anywhere in the repo.

## 8. Conventions

- **Commit messages**: short, present tense, describing the user-visible change; release commits are `x.y.z: What's New pages, README`.
- **Every release updates the What's New list in `Tour.swift` and the README.** Only features added since the version the user last saw are shown.
- **SwiftUI property wrappers**: `Components.swift` notes the Command Line Tools toolchain "lacks the SwiftUI macro plugin", and the views avoid `@State` (hover is tracked with an `ObservableObject` `HoverState`; there's one `@State` left in the whole codebase). `@Observable` from Observation is used for models. Follow the same patterns so the project keeps building with only the CLT. Unclear exactly which constructs fail; test a build after adding new SwiftUI features.
- Protocol code: frame format and source documented at the top of each driver. The probes are read-only and must never touch firmware-update channels (ChannelProbe.swift says so).
- Privacy: the model report never includes the Bluetooth address (ModelReport.swift).
- Sounds are synthesised in code (no recorded or borrowed audio). Brand disclaimer: not affiliated with any brand.
- User-facing text is plain and short.

## 9. Suggested next steps

1. Build with `VERSION=1.8.0 scripts/build.sh` and run `scripts/test.sh`; fix anything broken.
2. Make the build scripts read the version from one place instead of defaulting to `1.0.0` (e.g. a `VERSION` file).
3. Get real-device confirmation for Samsung, Sony, Nothing, Soundcore, Huawei and Pixel (ask the owner which buds he has access to); move verified ones in the README table.
4. Soundcore EQ; fuller Noise support once its protocol is known (use `--probe` and `--race-probe` style research).
5. Add a small backlog file so open ideas are tracked in the repo.
6. Optional cleanup: remove `Casks/budsbar.rb` (ask first; existing BudsBar users may still depend on the old cask in the tap).

## 10. Things to be careful with

- RFCOMM writes go to real hardware. Don't add firmware-update or factory-reset commands, and keep probes read-only.
- Don't change the bundle id, URL scheme or `Updater.repo`; installed copies and widgets depend on them.
- Releasing and updating the Homebrew tap reach real users. Check with the owner first.
