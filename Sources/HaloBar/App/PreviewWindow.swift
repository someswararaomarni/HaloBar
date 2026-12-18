import AppKit
import IOBluetooth
import SceneKit
import SwiftUI

/// `HaloBar --preview [samsung|realme]` opens the popover in a normal window with demo data.
/// Handy for UI work and screenshots without real earbuds.
enum PreviewWindow {
    static var window: NSWindow?

    static func showIfRequested() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--preview") else { return }
        if args.contains("dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        if args.contains("light") { NSApp.appearance = NSAppearance(named: .aqua) }
        let realme = args.count > i + 1 && args[i + 1] == "realme"
        let tab = args.count > i + 2 ? Tab(rawValue: args[i + 2].capitalized) : nil
        if let tab { UserDefaults.standard.set(tab.rawValue, forKey: "tab") }

        // --model "<name>" previews any model, e.g. --model "realme Buds T110" or --model "Galaxy Buds FE".
        let modelName = args.firstIndex(of: "--model").flatMap { args.count > $0 + 1 ? args[$0 + 1] : nil }
        let driver: BudsDriver
        if let modelName, let m = SamsungDriver.Model.detect(modelName) {
            driver = SamsungDriver(model: m)
        } else if let modelName, OppoDriver.matches(modelName) {
            driver = OppoDriver(name: modelName)
        } else if let modelName, let m = SonyDriver.Model.detect(modelName) {
            driver = SonyDriver(model: m)
        } else if let modelName, let m = NothingDriver.Model.detect(modelName) {
            driver = NothingDriver(model: m)
        } else if let modelName, JBLDriver.matches(modelName) {
            driver = JBLDriver(name: modelName)
        } else if let modelName, RedmiDriver.matches(modelName) {
            driver = RedmiDriver(name: modelName)
        } else if let modelName, PixelDriver.matches(modelName) {
            driver = PixelDriver(name: modelName)
        } else if let modelName, HuaweiDriver.matches(modelName) {
            driver = HuaweiDriver(name: modelName)
            driver.state.reportedFeatures.insert(.anc)
        } else if let modelName, SoundcoreDriver.matches(modelName) {
            driver = SoundcoreDriver(name: modelName)
        } else if let modelName, NoiseDriver.matches(modelName) {
            driver = NoiseDriver(name: modelName)
        } else {
            driver = realme ? OppoDriver(name: "realme Buds Air8") : SamsungDriver(model: .buds4Pro)
        }
        let s = driver.state
        s.batteryLeft = 86; s.batteryRight = 81; s.batteryCase = 54
        s.chargingCase = true
        s.wearLeft = .wearing; s.wearRight = .wearing
        // --wear out,case (left,right) and --charging-left preview the 3D reactions.
        if let w = args.firstIndex(of: "--wear"), args.count > w + 1 {
            let parts = args[w + 1].split(separator: ",").map(String.init)
            func wear(_ v: String) -> WearState { v == "out" ? .outOfEar : v == "case" ? .inCase : .wearing }
            if parts.count == 2 { s.wearLeft = wear(parts[0]); s.wearRight = wear(parts[1]) }
        }
        if args.contains("--charging-left") { s.chargingLeft = true }
        if args.contains("--charging-right") { s.chargingRight = true }
        if args.contains("--case-idle") { s.chargingCase = false }
        s.noiseMode = .anc
        if let m = args.firstIndex(of: "--mode"), args.count > m + 1, let mode = NoiseMode(rawValue: args[m + 1]) { s.noiseMode = mode }
        s.ancLevel = realme ? 0x08 : 1
        s.eqPreset = 1
        s.gameMode = false; s.detectConversations = true; s.detectConversationsDuration = 1
        s.sidetone = false; s.seamlessConnection = true; s.outsideDoubleTap = true
        s.hiResAudio = true; s.multipoint = true; s.touchLocked = false
        s.firmware = realme ? "1.1.0.104" : nil
        if driver is OppoDriver {
            // A budget model reports only touch controls and game mode; the Air8 reports everything.
            let basic = args.contains("basic")
            s.reportedFeatures = basic
                ? [.gameMode, .wearStatus, .gesture(.doubleTap), .gesture(.tripleTap)]
                : [.anc, .ancLevels, .gameMode, .hiRes, .multipoint, .linkedDevices, .wearStatus,
                   .gesture(.doubleTap), .gesture(.tripleTap), .gesture(.hold)]
        }
        if realme && !args.contains("basic") {
            LinkedDevice.thisMacAddress = "68:CA:C4:A9:F2:F0"
            s.linkedDevices = [
                LinkedDevice(address: "48:EF:1C:55:24:11", name: "Galaxy S24 Ultra", connected: true, active: false),
                LinkedDevice(address: "68:CA:C4:A9:F2:F0", name: "MacBook Air", connected: true, active: true),
                LinkedDevice(address: "48:74:12:E4:03:8C", name: "OnePlus Nord 2T 5G", connected: false, active: false),
            ]
        }
        for side in Side.allCases {
            s.gestureActions[GestureKey(side: side, gesture: .hold)] = driver is OppoDriver ? 0x08 : 2
            s.gestureActions[GestureKey(side: side, gesture: .doubleTap)] = 0x01
            s.gestureActions[GestureKey(side: side, gesture: .tripleTap)] = side == .left ? 0x05 : 0x06
        }

        let device = IOBluetoothDevice(addressString: "12-34-56-78-9A-BC")!
        let session = BudsSession(device: device, driver: driver)
        session.status = args.contains("connecting") ? .connecting : .connected
        let manager = DeviceManager.shared
        manager.panelVisible = true
        manager.session = args.contains("disconnected") ? nil : session

        // --export-sounds <dir>: every theme's sounds as WAV files.
        if let j = args.firstIndex(of: "--export-sounds"), args.count > j + 1 {
            SoundThemes.export(to: args[j + 1]); NSApp.terminate(nil)
        }
        // --pair-toast <phase> <path>: the pairing pop-up.
        if let j = args.firstIndex(of: "--pair-toast"), args.count > j + 2 {
            let phases: [String: PairAssistant.Phase] = ["looking": .looking, "ready": .ready, "pairing": .pairing,
                                                         "paired": .paired, "failed": .failed, "notFound": .notFound]
            PairToast.snapshot(phase: phases[args[j + 1]] ?? .ready, to: args[j + 2])
        }
        // --hud-phone <path>: the Send to Phone message.
        if let j = args.firstIndex(of: "--hud-phone"), args.count > j + 1 {
            HUD.show(symbol: "iphone.and.arrow.forward", text: "Disconnected", detail: "Tap SomeswaraRao's Buds4 Pro on your phone to connect.")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                if let v = HUD.view { snapshot(v, to: args[j + 1]) }
                NSApp.terminate(nil)
            }
        }
        // --volume-toast: shows the loud-volume pop-up.
        if let j = args.firstIndex(of: "--volume-toast"), args.count > j + 1 {
            VolumeToast.show(percent: 75, limit: VolumeGuard.limit)
            VolumeToast.snapshot(to: args[j + 1], after: 1.2)
        }
        // --toast-frames <dir>: the connect toast's animation as PNG frames.
        if let j = args.firstIndex(of: "--toast-frames"), args.count > j + 1 {
            ConnectToast.captureFrames(session, to: args[j + 1])
            return
        }
        let host = NSHostingView(rootView: PopoverView(manager: manager).background(.regularMaterial))
        let w = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 372, height: 700),
                         styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = "HaloBar Preview"
        w.titlebarAppearsTransparent = true
        w.contentView = host
        w.setContentSize(host.fittingSize)
        w.makeKeyAndOrderFront(nil)
        window = w

        // --frames <dir> [count]: the panel as PNG frames while the 3D buds spin (for the README GIF).
        if let j = args.firstIndex(of: "--frames"), args.count > j + 1 {
            let dir = args[j + 1]
            let count = args.count > j + 2 ? Int(args[j + 2]) ?? 48 : 48
            DeviceManager.shared.panelVisible = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                w.setContentSize(host.fittingSize)
                for k in 0..<count {
                    DispatchQueue.main.asyncAfter(deadline: .now() + Double(k) * 0.1) {
                        snapshot(host, to: String(format: "%@/frame-%03d.png", dir, k))
                        if k == count - 1 { NSApp.terminate(nil) }
                    }
                }
            }
        }
        if let j = args.firstIndex(of: "--snapshot"), args.count > j + 1 {
            let path = args[j + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                w.setContentSize(host.fittingSize)
                snapshot(host, to: path)
                NSApp.terminate(nil)
            }
        }
    }

    /// Renders the window content to PNG, compositing SceneKit views (which cacheDisplay can't capture).
    static func snapshot(_ view: NSView, to path: String) {
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        func walk(_ v: NSView) {
            if let scn = v as? SCNView {
                let frame = scn.convert(scn.bounds, to: view)
                let flipped = NSRect(x: frame.minX, y: view.isFlipped ? view.bounds.height - frame.maxY : frame.minY,
                                     width: frame.width, height: frame.height)
                scn.snapshot().draw(in: flipped)
            }
            v.subviews.forEach(walk)
        }
        walk(view)
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
