import AppKit
import SceneKit
import SwiftUI

// MARK: - Look (shape + color) per brand / model

enum BudShape: String { case blade, bean, stem, flatStem }
enum CaseShape: String { case clearLid, roundedSquare, pebble }

enum Finish: String, CaseIterable, Identifiable {
    case silver, white, graphite, black, blue, green, lavender, midnight, roseGold, sunset, aurora
    var id: String { rawValue }
    var title: String {
        switch self {
        case .roseGold: "Rose Gold"
        default: rawValue.capitalized
        }
    }

    /// Main shell color.
    var body: NSColor {
        switch self {
        case .silver: NSColor(white: 0.70, alpha: 1)
        case .white: NSColor(white: 0.96, alpha: 1)
        case .graphite: NSColor(white: 0.30, alpha: 1)
        case .black: NSColor(white: 0.10, alpha: 1)
        case .blue: NSColor(red: 0.30, green: 0.45, blue: 0.70, alpha: 1)
        case .green: NSColor(red: 0.55, green: 0.68, blue: 0.52, alpha: 1)
        case .lavender: NSColor(red: 0.72, green: 0.66, blue: 0.86, alpha: 1)
        case .midnight: NSColor(red: 0.10, green: 0.13, blue: 0.27, alpha: 1)
        case .roseGold: NSColor(red: 0.86, green: 0.64, blue: 0.58, alpha: 1)
        case .sunset: NSColor(red: 0.96, green: 0.52, blue: 0.36, alpha: 1)
        case .aurora: NSColor(red: 0.36, green: 0.78, blue: 0.74, alpha: 1)
        }
    }

    /// Glossy touch surface / trim.
    var trim: NSColor {
        switch self {
        case .silver: NSColor(white: 0.50, alpha: 1)
        case .white: NSColor(white: 0.86, alpha: 1)
        case .graphite: NSColor(white: 0.18, alpha: 1)
        case .black: NSColor(white: 0.04, alpha: 1)
        case .blue: NSColor(red: 0.18, green: 0.28, blue: 0.48, alpha: 1)
        case .green: NSColor(red: 0.38, green: 0.50, blue: 0.36, alpha: 1)
        case .lavender: NSColor(red: 0.56, green: 0.48, blue: 0.74, alpha: 1)
        case .midnight: NSColor(red: 0.62, green: 0.66, blue: 0.82, alpha: 1)
        case .roseGold: NSColor(red: 0.70, green: 0.46, blue: 0.42, alpha: 1)
        case .sunset: NSColor(red: 0.86, green: 0.30, blue: 0.48, alpha: 1)
        case .aurora: NSColor(red: 0.52, green: 0.40, blue: 0.86, alpha: 1)
        }
    }

    var metallic: Bool { [.silver, .graphite, .midnight, .roseGold].contains(self) }
    var swatch: Color { Color(nsColor: body) }
}

/// How the shell is rendered, on top of the colour.
enum Surface: String, CaseIterable, Identifiable {
    case standard, matte, chrome, frosted
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

struct BudsLook: Equatable {
    var surface: Surface = .standard
    var bud: BudShape
    var caseShape: CaseShape
    var lightStrip = false
    var finish: Finish
    /// Over-ear / on-ear headset: drawn as headphones with one battery instead of two buds and a case.
    var headphones = false
}

extension SamsungDriver {
    var defaultLook: BudsLook {
        switch model {
        case .buds3Pro, .buds4Pro: BudsLook(bud: .blade, caseShape: .clearLid, lightStrip: true, finish: .silver)
        case .buds3, .buds4, .buds3FE: BudsLook(bud: .blade, caseShape: .clearLid, finish: .white)
        case .buds2Pro: BudsLook(bud: .bean, caseShape: .roundedSquare, finish: .graphite)
        case .buds2, .budsFE: BudsLook(bud: .bean, caseShape: .roundedSquare, finish: .graphite)
        }
    }
}

extension OppoDriver {
    var defaultLook: BudsLook {
        switch brand {
        case .oneplus: BudsLook(bud: .flatStem, caseShape: .pebble, finish: .white)
        case .realme, .oppo: BudsLook(bud: .stem, caseShape: .pebble, finish: .graphite)
        }
    }
}

extension BudsDriver {
    /// Over-ear and on-ear headsets, by model name.
    var isHeadphones: Bool {
        let n = modelName.lowercased()
        if let s = self as? SonyDriver { return s.model.isHeadphones }
        if self is JBLDriver {
            // JBL earbuds carry these words; everything else (Tune 7xx, Live 6xx, Tour One…) is a headset.
            return !["buds", "beam", "flex", "wave", "peak", "live pro", "tour pro", "endurance", "free", "reflect"].contains { n.contains($0) }
        }
        if self is SoundcoreDriver { return ["life q", "space q", "space one", "life tune", "q20", "q30", "q35", "q45"].contains { n.contains($0) } }
        if self is HuaweiDriver { return n.contains("studio") }
        if self is NothingDriver { return n.contains("headphone") }
        return false
    }

    var defaultLook: BudsLook {
        var look = baseLook
        look.headphones = isHeadphones
        return look
    }

    private var baseLook: BudsLook {
        if let s = self as? SamsungDriver { return s.defaultLook }
        if let o = self as? OppoDriver { return o.defaultLook }
        if let s = self as? SonyDriver {
            return s.model.isHeadphones || s.model.rawValue.hasPrefix("WF-1000")
                ? BudsLook(bud: .bean, caseShape: .roundedSquare, finish: .black)
                : BudsLook(bud: .bean, caseShape: .pebble, finish: .white)
        }
        if self is JBLDriver { return BudsLook(bud: .bean, caseShape: .roundedSquare, finish: .black) }
        if self is RedmiDriver { return BudsLook(bud: .stem, caseShape: .pebble, finish: .graphite) }
        if self is PixelDriver { return BudsLook(bud: .bean, caseShape: .pebble, finish: .white) }
        if self is NothingDriver { return BudsLook(bud: .flatStem, caseShape: .roundedSquare, finish: .white) }
        if self is HuaweiDriver { return BudsLook(bud: .stem, caseShape: .pebble, finish: .white) }
        if self is SoundcoreDriver { return BudsLook(bud: .stem, caseShape: .pebble, finish: .black) }
        if self is NoiseDriver { return BudsLook(bud: .stem, caseShape: .pebble, finish: .black) }
        return BudsLook(bud: .stem, caseShape: .pebble, finish: .white)
    }
}

// MARK: - Scene construction

enum Buds3D {
    static func material(_ color: NSColor, metal: CGFloat = 0, rough: CGFloat = 0.35) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.metalness.contents = metal
        m.roughness.contents = rough
        return m
    }

    static func node(_ g: SCNGeometry, _ m: SCNMaterial, at p: SCNVector3,
                     euler: SCNVector3 = SCNVector3Zero, scale: SCNVector3 = SCNVector3(1, 1, 1)) -> SCNNode {
        g.materials = [m]
        let n = SCNNode(geometry: g)
        n.position = p
        n.eulerAngles = euler
        n.scale = scale
        return n
    }

    /// Set while a scene is built, so every shell part uses the chosen surface.
    static var surface: Surface = .standard

    static func shell(_ f: Finish) -> SCNMaterial {
        switch surface {
        case .standard: return material(f.body, metal: f.metallic ? 0.55 : 0.05, rough: f.metallic ? 0.28 : 0.42)
        case .matte: return material(f.body, metal: 0, rough: 0.95)
        case .chrome: return material(f.body, metal: 1, rough: 0.08)
        case .frosted:
            let m = material(f.body, metal: 0, rough: 0.25)
            m.transparency = 0.62
            m.transparencyMode = .dualLayer
            m.isDoubleSided = true
            return m
        }
    }
    static func gloss(_ f: Finish) -> SCNMaterial {
        switch surface {
        case .matte: return material(f.trim, metal: 0, rough: 0.8)
        case .chrome: return material(f.trim, metal: 1, rough: 0.05)
        default: return material(f.trim, metal: f.metallic ? 0.7 : 0.1, rough: 0.12)
        }
    }
    static let silicone = material(NSColor(white: 0.55, alpha: 1), rough: 0.85)
    static let chrome = material(NSColor(white: 0.85, alpha: 1), metal: 1, rough: 0.15)

    /// Ear tip + nozzle angled back and inwards from `origin` (towards the ear canal).
    static func tip(at origin: SCNVector3) -> [SCNNode] {
        let dir = SCNVector3(0.55, -0.1, -0.83)  // inwards, slightly down, backwards
        func along(_ d: CGFloat) -> SCNVector3 {
            SCNVector3(origin.x - 0.2 + dir.x * d, origin.y + dir.y * d, origin.z + dir.z * d)
        }
        let nozzle = node(SCNCylinder(radius: 0.15, height: 0.4), silicone, at: along(0.2))
        nozzle.look(at: along(1), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 1, 0))
        let ear = node(SCNSphere(radius: 0.24), silicone, at: along(0.45))
        ear.look(at: along(1), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 1, 0))
        ear.scale = SCNVector3(1, 0.72, 1)
        return [nozzle, ear]
    }

    static func bud(_ look: BudsLook) -> SCNNode {
        let root = SCNNode()
        let f = look.finish
        switch look.bud {
        case .blade:
            // Rounded head with a flat, faceted "blade" stem (Galaxy Buds3 / Buds4 generation).
            root.addChildNode(node(SCNSphere(radius: 0.58), shell(f), at: SCNVector3(0, 0.55, 0), scale: SCNVector3(1, 0.9, 0.85)))
            tip(at: SCNVector3(0.42, 0.6, 0)).forEach(root.addChildNode)
            let stem = node(SCNBox(width: 0.40, height: 1.45, length: 0.30, chamferRadius: 0.13), gloss(f),
                            at: SCNVector3(-0.12, -0.32, 0), euler: SCNVector3(0, 0, 0.14))
            root.addChildNode(stem)
            if look.lightStrip {
                let light = SCNMaterial()
                light.lightingModel = .constant
                light.diffuse.contents = NSColor.white
                light.emission.contents = NSColor.white
                stem.addChildNode(node(SCNBox(width: 0.05, height: 1.15, length: 0.02, chamferRadius: 0.02), light,
                                       at: SCNVector3(0.1, 0, 0.155)))
            }
        case .bean:
            // Stemless bean shape with a glossy touch panel (Galaxy Buds2 / Buds2 Pro / FE).
            root.addChildNode(node(SCNSphere(radius: 0.72), shell(f), at: SCNVector3Zero, scale: SCNVector3(1.15, 0.95, 0.8)))
            root.addChildNode(node(SCNSphere(radius: 0.6), gloss(f), at: SCNVector3(-0.05, 0.02, 0.36), scale: SCNVector3(1.05, 0.88, 0.42)))
            tip(at: SCNVector3(0.62, -0.05, -0.2)).forEach(root.addChildNode)
        case .stem:
            // Rounded head with a round stem and a chrome mic cap (Realme Buds Air / OPPO Enco).
            root.addChildNode(node(SCNSphere(radius: 0.54), shell(f), at: SCNVector3(0, 0.6, 0), scale: SCNVector3(1, 0.95, 0.9)))
            tip(at: SCNVector3(0.4, 0.62, 0)).forEach(root.addChildNode)
            root.addChildNode(node(SCNCapsule(capRadius: 0.17, height: 1.55), shell(f), at: SCNVector3(-0.08, -0.32, 0), euler: SCNVector3(0, 0, 0.1)))
            root.addChildNode(node(SCNCylinder(radius: 0.172, height: 0.08), chrome, at: SCNVector3(-0.16, -1.0, 0), euler: SCNVector3(0, 0, 0.1)))
            root.addChildNode(node(SCNBox(width: 0.2, height: 0.32, length: 0.02, chamferRadius: 0.06), gloss(f), at: SCNVector3(-0.02, 0.22, 0.17), euler: SCNVector3(0, 0, 0.1)))
        case .flatStem:
            // Head with a flat stem and inset glossy panel (OnePlus Buds).
            root.addChildNode(node(SCNSphere(radius: 0.54), shell(f), at: SCNVector3(0, 0.6, 0), scale: SCNVector3(1, 0.95, 0.9)))
            tip(at: SCNVector3(0.4, 0.62, 0)).forEach(root.addChildNode)
            let stem = node(SCNBox(width: 0.36, height: 1.5, length: 0.24, chamferRadius: 0.11), shell(f),
                            at: SCNVector3(-0.08, -0.32, 0), euler: SCNVector3(0, 0, 0.1))
            stem.addChildNode(node(SCNBox(width: 0.24, height: 0.9, length: 0.02, chamferRadius: 0.05), gloss(f), at: SCNVector3(0, 0.2, 0.125)))
            root.addChildNode(stem)
        }
        return root
    }

    /// Over-ear headphones: an arched headband, yokes, ear cups and cushions.
    static func headphones(_ look: BudsLook) -> SCNNode {
        let root = SCNNode()
        let f = look.finish
        // Headband and its padding: arcs drawn as polygons (SCNShape flattens curved arc segments).
        func arcBand(outer: CGFloat, inner: CGFloat, from: CGFloat, to: CGFloat, depth: CGFloat) -> SCNShape {
            let path = NSBezierPath()
            let steps = 24
            for k in 0...steps {
                let t = (from + (to - from) * CGFloat(k) / CGFloat(steps)) * .pi / 180
                let p = NSPoint(x: cos(t) * outer, y: sin(t) * outer)
                k == 0 ? path.move(to: p) : path.line(to: p)
            }
            for k in (0...steps).reversed() {
                let t = (from + (to - from) * CGFloat(k) / CGFloat(steps)) * .pi / 180
                path.line(to: NSPoint(x: cos(t) * inner, y: sin(t) * inner))
            }
            path.close()
            path.flatness = 0.01
            let shape = SCNShape(path: path, extrusionDepth: depth)
            shape.chamferRadius = 0.03
            return shape
        }
        root.addChildNode(node(arcBand(outer: 1.48, inner: 1.30, from: 8, to: 172, depth: 0.42), shell(f), at: SCNVector3(0, -0.15, 0)))
        root.addChildNode(node(arcBand(outer: 1.30, inner: 1.18, from: 45, to: 135, depth: 0.34), material(f.trim, rough: 0.85), at: SCNVector3(0, -0.15, 0)))
        for side in [-1.0, 1.0] {
            let x = CGFloat(side) * 1.36
            // Yoke from the band down to the cup.
            root.addChildNode(node(SCNBox(width: 0.1, height: 0.55, length: 0.22, chamferRadius: 0.04), gloss(f),
                                   at: SCNVector3(x, -0.1, 0)))
            // Ear cup (outer shell) and cushion facing inwards.
            root.addChildNode(node(SCNCylinder(radius: 0.6, height: 0.32), shell(f),
                                   at: SCNVector3(x, -0.72, 0), euler: SCNVector3(0, 0, CGFloat.pi / 2), scale: SCNVector3(1, 1, 1.25)))
            root.addChildNode(node(SCNTorus(ringRadius: 0.44, pipeRadius: 0.15), material(f.trim, rough: 0.9),
                                   at: SCNVector3(x - CGFloat(side) * 0.2, -0.72, 0), euler: SCNVector3(0, 0, CGFloat.pi / 2), scale: SCNVector3(1, 1, 1.25)))
            // Small accent disc on the outside of each cup.
            root.addChildNode(node(SCNCylinder(radius: 0.32, height: 0.02), gloss(f),
                                   at: SCNVector3(x + CGFloat(side) * 0.17, -0.72, 0), euler: SCNVector3(0, 0, CGFloat.pi / 2), scale: SCNVector3(1, 1, 1.25)))
        }
        root.position = SCNVector3(0, 0.3, 0)
        root.scale = SCNVector3(0.9, 0.9, 0.9)
        return root
    }

    static func chargingCase(_ look: BudsLook) -> SCNNode {
        let root = SCNNode()
        let f = look.finish
        let led = SCNMaterial()
        led.lightingModel = .constant
        led.diffuse.contents = NSColor.black
        let ledNode: SCNNode
        switch look.caseShape {
        case .clearLid:
            // Matte base with a translucent lid and the buds visible inside.
            root.addChildNode(node(SCNBox(width: 2.0, height: 0.95, length: 1.1, chamferRadius: 0.38), shell(f), at: SCNVector3(0, -0.35, 0)))
            let glass = material(NSColor(white: 1, alpha: 1), metal: 0, rough: 0.05)
            glass.transparency = 0.28
            glass.transparencyMode = .dualLayer
            glass.writesToDepthBuffer = false
            root.addChildNode(node(SCNBox(width: 2.0, height: 0.7, length: 1.1, chamferRadius: 0.32), glass, at: SCNVector3(0, 0.47, 0)))
            for x in [-0.45, 0.45] {
                root.addChildNode(node(SCNSphere(radius: 0.26), gloss(f), at: SCNVector3(CGFloat(x), 0.3, 0), scale: SCNVector3(1, 0.8, 0.9)))
            }
            ledNode = node(SCNSphere(radius: 0.035), led, at: SCNVector3(0, -0.45, 0.555))
        case .roundedSquare:
            // Squarish, softly rounded clamshell with a seam (Galaxy Buds2 / Buds2 Pro).
            root.addChildNode(node(SCNBox(width: 1.85, height: 1.6, length: 1.1, chamferRadius: 0.5), shell(f), at: SCNVector3Zero))
            root.addChildNode(node(SCNBox(width: 1.87, height: 0.025, length: 1.12, chamferRadius: 0.012),
                                   material(f.trim, rough: 0.6), at: SCNVector3(0, 0.22, 0)))
            ledNode = node(SCNSphere(radius: 0.035), led, at: SCNVector3(0, -0.1, 0.555))
        case .pebble:
            // Flattened pill-shaped case with an accent stripe (Realme / OnePlus).
            root.addChildNode(node(SCNCapsule(capRadius: 0.78, height: 2.45), shell(f), at: SCNVector3Zero,
                                   euler: SCNVector3(0, 0, CGFloat.pi / 2), scale: SCNVector3(1, 1, 0.68)))
            root.addChildNode(node(SCNBox(width: 0.55, height: 0.05, length: 0.02, chamferRadius: 0.02), chrome, at: SCNVector3(0, -0.3, 0.53)))
            ledNode = node(SCNSphere(radius: 0.035), led, at: SCNVector3(0, -0.12, 0.53))
        }
        ledNode.name = "led"
        root.addChildNode(ledNode)
        return root
    }

    static func environment() -> NSImage {
        let size = NSSize(width: 256, height: 128)
        let img = NSImage(size: size)
        img.lockFocus()
        NSGradient(colors: [NSColor(white: 1, alpha: 1), NSColor(white: 0.75, alpha: 1), NSColor(white: 0.25, alpha: 1)])!
            .draw(in: NSRect(origin: .zero, size: size), angle: -90)
        img.unlockFocus()
        return img
    }

    static func scene(_ look: BudsLook) -> SCNScene {
        surface = look.surface
        defer { surface = .standard }
        let scene = SCNScene()
        scene.background.contents = NSColor.clear
        scene.lightingEnvironment.contents = environment()
        scene.lightingEnvironment.intensity = 1.4

        let stage = SCNNode()
        stage.eulerAngles = SCNVector3(0.16, 0, 0)
        scene.rootNode.addChildNode(stage)

        if look.headphones {
            // One headset, named "case" so it gets the same slow spin and rest pose.
            let set = headphones(look)
            set.name = "case"
            set.eulerAngles = SCNVector3(0, -0.35, 0)
            stage.addChildNode(set)
        } else {
        let left = bud(look)
        left.name = "left"
        let leftHolder = SCNNode()
        leftHolder.name = "leftHolder"
        leftHolder.position = SCNVector3(-2.45, 0.05, 0)
        leftHolder.addChildNode(left)
        let right = bud(look)
        right.name = "right"
        let rightHolder = SCNNode()
        rightHolder.name = "rightHolder"
        rightHolder.position = SCNVector3(2.45, 0.05, 0)
        rightHolder.eulerAngles = SCNVector3(0, CGFloat.pi, 0)
        rightHolder.addChildNode(right)
        let box = chargingCase(look)
        box.name = "case"
        box.scale = SCNVector3(0.92, 0.92, 0.92)
        [leftHolder, rightHolder, box].forEach(stage.addChildNode)

        // Rest pose: a pleasant three-quarter view.
        left.eulerAngles = SCNVector3(0, 0.5, 0)
        right.eulerAngles = SCNVector3(0, 0.5, 0)
        box.eulerAngles = SCNVector3(0, -0.35, 0)
        }

        let key = SCNLight()
        key.type = .directional
        key.intensity = 900
        let keyNode = SCNNode()
        keyNode.light = key
        keyNode.eulerAngles = SCNVector3(-0.7, 0.5, 0)
        scene.rootNode.addChildNode(keyNode)

        let fill = SCNLight()
        fill.type = .ambient
        fill.intensity = 220
        let fillNode = SCNNode()
        fillNode.light = fill
        scene.rootNode.addChildNode(fillNode)

        let camera = SCNCamera()
        camera.fieldOfView = 30
        camera.wantsHDR = false
        let camNode = SCNNode()
        camNode.camera = camera
        camNode.name = "camera"
        camNode.position = SCNVector3(0, 0.15, 6.6)
        scene.rootNode.addChildNode(camNode)
        return scene
    }

    static func setSpinning(_ scene: SCNScene, _ on: Bool) {
        let left = scene.rootNode.childNode(withName: "left", recursively: true)
        let right = scene.rootNode.childNode(withName: "right", recursively: true)
        let box = scene.rootNode.childNode(withName: "case", recursively: true)
        for (i, n) in [left, right, box].enumerated() {
            guard let n else { continue }
            if on {
                guard n.action(forKey: "spin") == nil else { continue }
                let duration: TimeInterval = n === box ? 14 : 9
                let spin = SCNAction.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: duration))
                n.runAction(spin, forKey: "spin")
                if n !== box {
                    let up = SCNAction.moveBy(x: 0, y: 0.09, z: 0, duration: 1.7)
                    up.timingMode = .easeInEaseOut
                    let bob = SCNAction.sequence([.wait(duration: Double(i) * 0.8), .repeatForever(.sequence([up, up.reversed()]))])
                    n.runAction(bob, forKey: "bob")
                }
            } else {
                n.removeAction(forKey: "spin")
                n.removeAction(forKey: "bob")
                let rest: CGFloat = n === box ? -0.35 : 0.5
                let back = SCNAction.group([.rotateTo(x: 0, y: rest, z: 0, duration: 0.6, usesShortestUnitArc: true),
                                            .move(to: SCNVector3Zero, duration: 0.6)])
                back.timingMode = .easeOut
                n.runAction(back)
            }
        }
    }

    /// Set when buds connect; the next 3D view shown within a few minutes plays the fly-out once.
    static var flyOutPending: Date?

    /// The buds rise out of the case and glide to their places, like opening the lid on a phone.
    static func playFlyOut(_ scene: SCNScene) {
        guard UserDefaults.standard.object(forKey: "connectAnimation") as? Bool ?? true else { return }
        let box = scene.rootNode.childNode(withName: "case", recursively: true)
        for (name, side) in [("leftHolder", -1.0), ("rightHolder", 1.0)] {
            guard let h = scene.rootNode.childNode(withName: name, recursively: true) else { continue }
            // Lands where its live state has put it (in the case it lands smaller and faded).
            let home = h.position, homeScale = h.scale.x, homeOpacity = h.opacity
            h.removeAction(forKey: "place")
            h.position = SCNVector3(0.0, -0.1, 0)
            h.scale = SCNVector3(0.35, 0.35, 0.35)
            h.opacity = 0
            let rise = SCNAction.group([.move(to: SCNVector3(side * 0.5, 1.15, 0.3), duration: 0.45),
                                        .fadeIn(duration: 0.25), .scale(to: 0.8, duration: 0.45)])
            rise.timingMode = .easeOut
            let glide = SCNAction.group([.move(to: home, duration: 0.55), .scale(to: homeScale, duration: 0.55),
                                        .fadeOpacity(to: homeOpacity, duration: 0.55)])
            glide.timingMode = .easeInEaseOut
            h.runAction(.sequence([.wait(duration: 0.15 + (side > 0 ? 0.12 : 0)), rise, glide]), forKey: "place")
        }
        if let box {
            let pop = SCNAction.sequence([.scale(to: 0.98, duration: 0.12), .scale(to: 0.92, duration: 0.25)])
            box.runAction(pop)
        }
    }

    /// How far left and right of the case each bud sits, per scene, so the buds stand right above
    /// the Left and Right labels however wide or short the view is.
    static var homeX: [ObjectIdentifier: CGFloat] = [:]

    /// Places the buds for a view of this width-to-height ratio. The labels below sit at 1/6 and 5/6
    /// of the width, so the buds go two thirds of the way from the centre to the edge.
    static func fit(_ scene: SCNScene, aspect: CGFloat, live: LiveState) {
        let halfWidth = 6.6 * tan(15 * CGFloat.pi / 180) * aspect   // camera: 30° vertical view, 6.6 away
        let x = min(max(halfWidth * 2 / 3, 2.2), 7)
        let key = ObjectIdentifier(scene)
        guard abs((homeX[key] ?? 0) - x) > 0.02 else { return }
        homeX[key] = x
        apply(scene, live, animated: false)
    }

    struct LiveState: Equatable {
        var left: WearState = .unknown, right: WearState = .unknown
        var chargingLeft = false, chargingRight = false
    }

    /// Buds react to what they report: in the case they settle into it, out of the ear they lie tilted,
    /// and while charging they glow softly.
    static func apply(_ scene: SCNScene, _ s: LiveState, animated: Bool = true) {
        let x = homeX[ObjectIdentifier(scene)] ?? 2.45
        for (side, wear, charging, home) in [("left", s.left, s.chargingLeft, SCNVector3(-x, 0.05, 0)),
                                             ("right", s.right, s.chargingRight, SCNVector3(x, 0.05, 0))] {
            guard let holder = scene.rootNode.childNode(withName: side + "Holder", recursively: true) else { continue }
            let sign: CGFloat = side == "left" ? 1 : -1
            let target: (SCNVector3, CGFloat, CGFloat)   // position, scale, tilt
            switch wear {
            // Stays in its own slot, so left, case and right always line up with the labels below;
            // it sits a little lower and smaller, and fades, to show it's put away.
            case .inCase: target = (SCNVector3(home.x, home.y - 0.2, home.z), 0.8, 0)
            case .outOfEar: target = (SCNVector3(home.x, home.y - 0.25, home.z), 1, sign * -0.45)   // lying tipped over
            default: target = (home, 1, 0)
            }
            let yaw: CGFloat = side == "left" ? 0 : .pi
            let opacity: CGFloat = wear == .inCase ? 0.4 : 1
            _ = sign
            if animated {
                let move = SCNAction.group([.move(to: target.0, duration: 0.6), .scale(to: target.1, duration: 0.6),
                                            .rotateTo(x: 0, y: yaw, z: target.2, duration: 0.6),
                                            .fadeOpacity(to: opacity, duration: 0.6)])
                move.timingMode = .easeInEaseOut
                holder.runAction(move, forKey: "place")
            } else {
                holder.removeAction(forKey: "place")
                holder.position = target.0
                holder.scale = SCNVector3(target.1, target.1, target.1)
                holder.eulerAngles = SCNVector3(0, yaw, target.2)
                holder.opacity = opacity
            }
            setGlow(holder, on: charging)
        }
    }

    /// A soft green halo that breathes around a charging bud.
    static func setGlow(_ holder: SCNNode, on: Bool) {
        let existing = holder.childNode(withName: "glow", recursively: false)
        if on, existing == nil {
            let m = SCNMaterial()
            m.lightingModel = .constant
            m.diffuse.contents = NSColor.systemGreen.withAlphaComponent(0.35)
            m.blendMode = .add
            m.writesToDepthBuffer = false
            let g = SCNNode(geometry: SCNSphere(radius: 0.95))
            g.geometry?.materials = [m]
            g.name = "glow"
            g.opacity = 0
            holder.addChildNode(g)
            let breathe = SCNAction.sequence([.fadeOpacity(to: 0.55, duration: 1.1), .fadeOpacity(to: 0.12, duration: 1.1)])
            breathe.timingMode = .easeInEaseOut
            g.runAction(.repeatForever(breathe))
        } else if !on, let existing {
            existing.runAction(.sequence([.fadeOut(duration: 0.4), .removeFromParentNode()]))
        }
    }

    static func setDimmed(_ scene: SCNScene, name: String, _ dim: Bool) {
        guard let n = scene.rootNode.childNode(withName: name, recursively: true) else { return }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.4
        n.opacity = dim ? 0.35 : 1
        SCNTransaction.commit()
    }

    static func setLED(_ scene: SCNScene, charging: Bool) {
        let led = scene.rootNode.childNode(withName: "led", recursively: true)
        let color = charging ? NSColor.systemGreen : NSColor(white: 0.15, alpha: 1)
        led?.geometry?.firstMaterial?.diffuse.contents = color
        led?.geometry?.firstMaterial?.emission.contents = charging ? NSColor.systemGreen : NSColor.black
        if charging, led?.action(forKey: "pulse") == nil {
            let pulse = SCNAction.sequence([.scale(to: 1.8, duration: 0.9), .scale(to: 1, duration: 0.9)])
            pulse.timingMode = .easeInEaseOut
            led?.runAction(.repeatForever(pulse), forKey: "pulse")
        } else if !charging {
            led?.removeAction(forKey: "pulse")
            led?.scale = SCNVector3(1, 1, 1)
        }
    }
}

// MARK: - SwiftUI wrapper

/// Live 3D render of the earbuds and case. Spins while connected; drag to turn it yourself.
struct BudsSceneView: NSViewRepresentable {
    let look: BudsLook
    let spinning: Bool
    var connected = false
    var leftDimmed = false
    var rightDimmed = false
    var caseCharging = false
    var live = Buds3D.LiveState()

    final class Coordinator { var look: BudsLook?; var live: Buds3D.LiveState? }
    func makeCoordinator() -> Coordinator { Coordinator() }

    /// Re-places the buds whenever the view changes size.
    final class FittingView: SCNView {
        var live = Buds3D.LiveState()
        var headphones = false
        override func layout() {
            super.layout()
            fitBuds()
        }
        func fitBuds() {
            guard !headphones, let scene, bounds.height > 1 else { return }
            Buds3D.fit(scene, aspect: bounds.width / bounds.height, live: live)
        }
    }

    func makeNSView(context: Context) -> SCNView {
        let v = FittingView(frame: .zero, options: nil)
        v.backgroundColor = .clear
        v.wantsLayer = true
        v.layer?.isOpaque = false
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 60
        v.allowsCameraControl = true
        v.defaultCameraController.interactionMode = .orbitTurntable
        v.defaultCameraController.maximumVerticalAngle = 25
        v.defaultCameraController.minimumVerticalAngle = -10
        v.rendersContinuously = false
        return v
    }

    func updateNSView(_ v: SCNView, context: Context) {
        if context.coordinator.look != look || v.scene == nil {
            v.scene = Buds3D.scene(look)
            v.pointOfView = v.scene?.rootNode.childNode(withName: "camera", recursively: false)
            context.coordinator.look = look
            context.coordinator.live = nil
        }
        guard let scene = v.scene else { return }
        // Only while the panel is on screen (spinning), otherwise it would play unseen in the hidden panel.
        if connected, spinning, !look.headphones, let at = Buds3D.flyOutPending, Date().timeIntervalSince(at) < 300 {
            LogFile.append("3D: fly-out")
            Buds3D.flyOutPending = nil
            Buds3D.playFlyOut(scene)
        }
        Buds3D.setSpinning(scene, spinning)
        if !look.headphones, context.coordinator.live != live {
            // Animate only while the view is playing; otherwise SceneKit actions would never run.
            Buds3D.apply(scene, live, animated: context.coordinator.live != nil && spinning)
            context.coordinator.live = live
        }
        if let f = v as? FittingView {
            f.live = live
            f.headphones = look.headphones
            f.fitBuds()
        }
        Buds3D.setLED(scene, charging: caseCharging)
        v.isPlaying = spinning
    }
}
