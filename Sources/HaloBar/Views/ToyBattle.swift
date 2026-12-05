import AppKit
import SwiftUI
import SceneKit

/// Toy-style 3D scene (sample): a toy Norse thunder god (from the myths) protects a listener from a frost
/// giant roaring blasts of noise. The noise mode decides how the battle goes.
final class ToyBattle {
    enum Mode { case anc, ambient, off, adaptive, charging }

    /// Picks the battle for what the buds report.
    static func mode(for kind: HeroScene.Kind, noise: NoiseMode?) -> Mode {
        switch kind {
        case .budsInCase, .caseCable, .oneCharging: return .charging
        case .listening:
            switch noise {
            case .anc?: return .anc
            case .ambient?: return .ambient
            case .adaptive?: return .adaptive
            default: return .off
            }
        }
    }

    /// No lightning flashes when macOS's Reduce Motion is on.
    var reduceMotion = false

    let scene = SCNScene()
    let camera = SCNNode()
    private let accent: NSColor
    private let volt = SCNNode(), voltArm = SCNNode(), axeHead = SCNNode(), voltWave = SCNNode()
    private let rumble = SCNNode(), rumbleHead = SCNNode(), rumbleEye = SCNNode(), speaker = SCNNode()
    private let listener = SCNNode(), listenerHead = SCNNode(), earGlow = SCNNode()
    private let dome = SCNNode()
    private let caseNode = SCNNode()
    private var blasts: [SCNNode] = []
    private var sparks: [SCNNode] = []
    private var bolt: [SCNNode] = []
    private var zs: [SCNNode] = []
    private var notes: [SCNNode] = []

    init(accent: NSColor) {
        self.accent = accent
        scene.background.contents = NSColor(srgbRed: 0.83, green: 0.86, blue: 0.97, alpha: 1)
        let cam = SCNCamera(); cam.fieldOfView = 33; cam.wantsHDR = false
        camera.camera = cam
        camera.position = SCNVector3(0.1, 1.3, 4.9)
        camera.look(at: SCNVector3(0.1, 0.95, 0))
        scene.rootNode.addChildNode(camera)

        let amb = SCNLight(); amb.type = .ambient; amb.intensity = 420
        let ambN = SCNNode(); ambN.light = amb; scene.rootNode.addChildNode(ambN)
        let key = SCNLight(); key.type = .directional; key.intensity = 900; key.castsShadow = true
        key.shadowMode = .deferred; key.shadowRadius = 8; key.shadowSampleCount = 8
        key.shadowColor = NSColor(white: 0, alpha: 0.3)
        let keyN = SCNNode(); keyN.light = key; keyN.position = SCNVector3(-2, 6, 5); keyN.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(keyN)
        let rim = SCNLight(); rim.type = .omni; rim.intensity = 300; rim.color = NSColor(srgbRed: 0.75, green: 0.8, blue: 1, alpha: 1)
        let rimN = SCNNode(); rimN.light = rim; rimN.position = SCNVector3(2, 3, -3)
        scene.rootNode.addChildNode(rimN)

        // A round toy stage.
        let stage = SCNNode(geometry: SCNCylinder(radius: 3.2, height: 0.25))
        stage.geometry?.materials = [Self.plastic(NSColor(srgbRed: 0.97, green: 0.95, blue: 1, alpha: 1))]
        stage.position = SCNVector3(0, -0.125, 0)
        scene.rootNode.addChildNode(stage)

        buildListener()
        buildVolt()
        buildRumble()
        buildEffects()
    }

    // MARK: Materials and parts

    static func plastic(_ c: NSColor, rough: CGFloat = 0.28) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = c
        m.roughness.contents = rough
        m.metalness.contents = 0
        return m
    }

    static func glow(_ c: NSColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = c
        m.writesToDepthBuffer = false
        return m
    }

    @discardableResult
    func part(_ g: SCNGeometry, _ m: SCNMaterial, _ p: SCNVector3, in parent: SCNNode, scale: SCNVector3? = nil) -> SCNNode {
        g.materials = [m]
        let n = SCNNode(geometry: g)
        n.position = p
        if let scale { n.scale = scale }
        n.castsShadow = true
        parent.addChildNode(n)
        return n
    }

    func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }

    /// Big-headed toy proportions: a round head, eyes, a small body and stubby legs.
    func toyBody(_ root: SCNNode, head: SCNNode, skin: NSColor, top: NSColor, legs: NSColor, headR: CGFloat = 0.34) {
        func p(_ c: NSColor, _ r: CGFloat) -> SCNMaterial { Self.plastic(c, rough: r) }
        part(SCNCapsule(capRadius: 0.22, height: 0.62), p(top, 0.28), SCNVector3(0, 0.62, 0), in: root)
        for s in [-1.0, 1.0] {
            part(SCNCapsule(capRadius: 0.09, height: 0.36), p(legs, 0.3), SCNVector3(0.0, 0.2, s * 0.11), in: root)
            part(SCNBox(width: 0.24, height: 0.1, length: 0.15, chamferRadius: 0.05), p(rgb(0.2, 0.2, 0.24), 0.3), SCNVector3(0.05, 0.04, s * 0.11), in: root)
        }
        head.position = SCNVector3(0, 1.22, 0)
        root.addChildNode(head)
        part(SCNSphere(radius: headR), p(skin, 0.35), SCNVector3Zero, in: head)
        for s in [-1.0, 1.0] {
            let eye = part(SCNSphere(radius: 0.045), p(rgb(0.08, 0.08, 0.1), 0.1), SCNVector3(headR * 0.86, 0.04, s * 0.12), in: head)
            part(SCNSphere(radius: 0.014), Self.glow(.white), SCNVector3(0.03, 0.02, 0.01), in: eye)
        }
    }

    // MARK: Characters

    func buildListener() {
        listener.position = SCNVector3(-0.15, 0, 0.35)
        listener.eulerAngles.y = -1.05
        scene.rootNode.addChildNode(listener)
        toyBody(listener, head: listenerHead, skin: rgb(0.93, 0.74, 0.6), top: rgb(0.98, 0.74, 0.3), legs: rgb(0.3, 0.4, 0.62))
        part(SCNSphere(radius: 0.355), Self.plastic(rgb(0.22, 0.14, 0.1), rough: 0.6), SCNVector3(-0.1, 0.12, 0), in: listenerHead,
             scale: SCNVector3(0.95, 0.75, 1.02))
        for s in [-1.0, 1.0] {
            part(SCNSphere(radius: 0.07), Self.plastic(.white, rough: 0.2), SCNVector3(0, -0.02, s * 0.34), in: listenerHead)
            part(SCNSphere(radius: 0.03), Self.glow(accent), SCNVector3(0, -0.02, s * 0.4), in: listenerHead)
        }
        earGlow.geometry = SCNSphere(radius: 0.16)
        earGlow.geometry?.materials = [Self.glow(accent.withAlphaComponent(0.55))]
        earGlow.position = SCNVector3(0, -0.02, 0.36)
        earGlow.opacity = 0
        listenerHead.addChildNode(earGlow)
    }

    /// A toy Norse thunder god from the old myths: red braided beard, plain iron cap, fur cloak and a
    /// short-handled war hammer with glowing runes.
    func buildVolt() {
        volt.position = SCNVector3(-1.55, 0, -0.1)
        volt.eulerAngles.y = -0.75
        scene.rootNode.addChildNode(volt)
        let tunic = rgb(0.32, 0.45, 0.3), fur = rgb(0.45, 0.3, 0.18), red = rgb(0.78, 0.36, 0.16)
        let skin = rgb(0.9, 0.7, 0.55)
        toyBody(volt, head: SCNNode(), skin: skin, top: tunic, legs: rgb(0.36, 0.27, 0.2))
        let head = volt.childNodes.last!
        // Iron cap with a rim and a nose guard.
        part(SCNSphere(radius: 0.35), Self.plastic(rgb(0.62, 0.64, 0.68), rough: 0.25), SCNVector3(-0.02, 0.1, 0), in: head,
             scale: SCNVector3(1, 0.7, 1.02))
        part(SCNTorus(ringRadius: 0.33, pipeRadius: 0.03), Self.plastic(rgb(0.5, 0.52, 0.56), rough: 0.25), SCNVector3(0, 0.08, 0), in: head)
        part(SCNBox(width: 0.04, height: 0.14, length: 0.05, chamferRadius: 0.02), Self.plastic(rgb(0.5, 0.52, 0.56), rough: 0.25), SCNVector3(0.34, 0.0, 0), in: head)
        // Big red beard with two braids, and a moustache.
        part(SCNSphere(radius: 0.2), Self.plastic(red, rough: 0.7), SCNVector3(0.2, -0.22, 0), in: head, scale: SCNVector3(0.8, 1.1, 1.3))
        for z in [-0.08, 0.08] {
            for k in 0..<3 {
                part(SCNSphere(radius: 0.05), Self.plastic(red, rough: 0.7), SCNVector3(0.22, -0.42 - Double(k) * 0.08, z), in: head)
            }
        }
        part(SCNCapsule(capRadius: 0.035, height: 0.24), Self.plastic(red, rough: 0.7), SCNVector3(0.33, -0.08, 0), in: head)
            .eulerAngles.x = .pi / 2
        // Fur cloak with a cream fur collar.
        let cloak = part(SCNBox(width: 0.08, height: 0.66, length: 0.5, chamferRadius: 0.04), Self.plastic(fur, rough: 0.8), SCNVector3(-0.2, 0.6, 0), in: volt)
        cloak.eulerAngles.z = -0.1
        part(SCNTorus(ringRadius: 0.2, pipeRadius: 0.07), Self.plastic(rgb(0.93, 0.88, 0.78), rough: 0.9), SCNVector3(0, 0.95, 0), in: volt)
        part(SCNTorus(ringRadius: 0.21, pipeRadius: 0.035), Self.plastic(fur, rough: 0.6), SCNVector3(0, 0.45, 0), in: volt)   // belt
        // Arm holding the war hammer.
        voltArm.position = SCNVector3(0, 0.82, 0.24)
        volt.addChildNode(voltArm)
        part(SCNCapsule(capRadius: 0.08, height: 0.4), Self.plastic(tunic), SCNVector3(0, -0.17, 0), in: voltArm)
        let hammer = SCNNode()
        hammer.position = SCNVector3(0, -0.34, 0)
        voltArm.addChildNode(hammer)
        part(SCNCylinder(radius: 0.035, height: 0.42), Self.plastic(rgb(0.45, 0.3, 0.18), rough: 0.6), SCNVector3(0, -0.12, 0), in: hammer)
        axeHead.position = SCNVector3(0, -0.36, 0)
        hammer.addChildNode(axeHead)
        let block = part(SCNBox(width: 0.34, height: 0.2, length: 0.22, chamferRadius: 0.04), Self.plastic(rgb(0.55, 0.57, 0.62), rough: 0.2), SCNVector3Zero, in: axeHead)
        block.eulerAngles.z = .pi / 2
        part(SCNBox(width: 0.02, height: 0.12, length: 0.12, chamferRadius: 0.01), Self.glow(accent), SCNVector3(0.115, 0, 0), in: axeHead)   // runes
        part(SCNSphere(radius: 0.2), Self.glow(accent.withAlphaComponent(0.25)), SCNVector3.init(0, 0, 0), in: axeHead)
        // Other arm (waves when it's calm).
        voltWave.position = SCNVector3(0, 0.82, -0.24)
        volt.addChildNode(voltWave)
        part(SCNCapsule(capRadius: 0.08, height: 0.4), Self.plastic(tunic), SCNVector3(0, -0.17, 0), in: voltWave)
        part(SCNSphere(radius: 0.08), Self.plastic(skin), SCNVector3(0, -0.36, 0), in: voltWave)
    }

    /// A big, grumpy toy frost giant from the myths: icy blue, frosty beard and spiky white hair.
    /// It roars blasts of noise at the listener.
    func buildRumble() {
        rumble.position = SCNVector3(1.8, 0, -0.25)
        rumble.eulerAngles.y = -2.3
        rumble.scale = SCNVector3(1.3, 1.3, 1.3)
        scene.rootNode.addChildNode(rumble)
        let ice = rgb(0.56, 0.74, 0.9), frost = rgb(0.95, 0.98, 1), dark = rgb(0.3, 0.4, 0.55)
        toyBody(rumble, head: rumbleHead, skin: ice, top: rgb(0.38, 0.5, 0.68), legs: dark, headR: 0.36)
        // Spiky frost hair and beard.
        for k in 0..<6 {
            let spike = part(SCNCone(topRadius: 0, bottomRadius: 0.07, height: 0.22), Self.plastic(frost, rough: 0.3),
                             SCNVector3(-0.05 + Double(k % 3) * 0.04, 0.33, -0.2 + Double(k) * 0.08), in: rumbleHead)
            spike.eulerAngles.x = CGFloat(-0.5 + Double(k) * 0.2)
        }
        part(SCNSphere(radius: 0.22), Self.plastic(frost, rough: 0.5), SCNVector3(0.2, -0.24, 0), in: rumbleHead, scale: SCNVector3(0.8, 1, 1.3))
        // Angry brow over glowing icy eyes.
        rumbleEye.geometry = SCNBox(width: 0.05, height: 0.06, length: 0.34, chamferRadius: 0.02)
        rumbleEye.geometry?.materials = [Self.glow(rgb(0.7, 0.95, 1))]
        rumbleEye.position = SCNVector3(0.33, 0.06, 0)
        rumbleHead.addChildNode(rumbleEye)
        part(SCNBox(width: 0.06, height: 0.05, length: 0.38, chamferRadius: 0.02), Self.plastic(frost, rough: 0.4), SCNVector3(0.34, 0.15, 0), in: rumbleHead)
            .eulerAngles.x = 0.1
        // The roar comes from the mouth.
        speaker.position = SCNVector3(0.36, 1.1, 0)
        rumble.addChildNode(speaker)
        part(SCNSphere(radius: 0.07), Self.plastic(rgb(0.25, 0.15, 0.25), rough: 0.5), SCNVector3Zero, in: speaker, scale: SCNVector3(0.5, 1, 1.2))
        // Ice armour on the shoulders.
        for z in [-0.3, 0.3] {
            part(SCNSphere(radius: 0.13), Self.plastic(frost, rough: 0.2), SCNVector3(0, 0.9, z), in: rumble)
        }
    }

    func buildEffects() {
        dome.geometry = SCNSphere(radius: 0.95)
        let glass = SCNMaterial()
        glass.lightingModel = .physicallyBased
        glass.diffuse.contents = accent.withAlphaComponent(0.22)
        glass.roughness.contents = 0.05
        glass.transparency = 0.25
        glass.isDoubleSided = true
        glass.writesToDepthBuffer = false
        glass.fresnelExponent = 2
        dome.geometry?.materials = [glass]
        dome.position = SCNVector3(-0.15, 0.85, 0.35)
        scene.rootNode.addChildNode(dome)

        for _ in 0..<3 {
            let r = SCNNode(geometry: SCNTorus(ringRadius: 0.16, pipeRadius: 0.025))
            r.geometry?.materials = [Self.glow(rgb(0.75, 0.9, 1))]
            r.eulerAngles.z = .pi / 2
            scene.rootNode.addChildNode(r)
            blasts.append(r)
        }
        for _ in 0..<10 {
            let s = SCNNode(geometry: SCNSphere(radius: 0.035))
            s.geometry?.materials = [Self.glow(accent)]
            s.opacity = 0
            scene.rootNode.addChildNode(s)
            sparks.append(s)
        }
        for _ in 0..<6 {
            let seg = SCNNode(geometry: SCNBox(width: 0.05, height: 0.2, length: 0.05, chamferRadius: 0.02))
            seg.geometry?.materials = [Self.glow(accent.blended(withFraction: 0.4, of: .white) ?? accent)]
            seg.opacity = 0
            scene.rootNode.addChildNode(seg)
            bolt.append(seg)
        }
        for _ in 0..<3 {
            let z = SCNNode(geometry: SCNText(string: "z", extrusionDepth: 0.02))
            (z.geometry as? SCNText)?.font = NSFont.systemFont(ofSize: 0.3, weight: .bold)
            z.geometry?.materials = [Self.glow(rgb(0.45, 0.42, 0.6))]
            z.opacity = 0
            scene.rootNode.addChildNode(z)
            zs.append(z)
        }
        for _ in 0..<3 {
            let n = SCNNode(geometry: SCNSphere(radius: 0.045))
            n.geometry?.materials = [Self.glow(accent)]
            scene.rootNode.addChildNode(n)
            notes.append(n)
        }
        caseNode.position = SCNVector3(-0.15, 0, 0.35)
        caseNode.isHidden = true
        scene.rootNode.addChildNode(caseNode)
        part(SCNBox(width: 0.7, height: 0.32, length: 0.46, chamferRadius: 0.15), Self.plastic(.white, rough: 0.2), SCNVector3(0, 0.18, 0), in: caseNode)
        let lid = part(SCNBox(width: 0.7, height: 0.12, length: 0.46, chamferRadius: 0.06), Self.plastic(rgb(0.95, 0.95, 0.97), rough: 0.2), SCNVector3(-0.2, 0.42, 0), in: caseNode)
        lid.eulerAngles.z = 0.9
        for s in [-1.0, 1.0] {
            part(SCNSphere(radius: 0.09), Self.plastic(.white, rough: 0.2), SCNVector3(Double(s) * 0.15, 0.36, 0), in: caseNode)
        }
        part(SCNSphere(radius: 0.035), Self.glow(.green), SCNVector3(0.36, 0.16, 0), in: caseNode)
    }

    // MARK: Animation

    func update(_ t: Double, _ mode: Mode) {
        let charging = mode == .charging
        listener.isHidden = charging
        caseNode.isHidden = !charging
        let head = SCNVector3(-0.15, 1.22, 0.35)
        let speakerPos = speaker.worldPosition
        let shieldUp = mode == .anc || mode == .adaptive
        // A stormy sky while the battle is on, clear skies otherwise.
        scene.background.contents = mode == .anc ? rgb(0.55, 0.6, 0.78) : mode == .adaptive ? rgb(0.68, 0.72, 0.88) : rgb(0.83, 0.86, 0.97)

        // Idle bobbing, like a toy on a spring.
        volt.position.y = CGFloat(abs(sin(t * 3)) * 0.03)
        listenerHead.eulerAngles.z = CGFloat(sin(t * 2.2) * 0.08)   // nodding along to music

        // Volt: raises the axe to hold the shield, zaps the case when charging, waves when it's calm.
        let raise: Double = shieldUp ? 2.6 : charging ? (2.2 + 0.5 * max(0, sin(t * 4))) : mode == .ambient ? 1.3 : 0.2
        voltArm.eulerAngles.z = CGFloat(raise)
        voltWave.eulerAngles.z = mode == .off ? CGFloat(2.4 + sin(t * 8) * 0.35) : 0.15
        axeHead.scale = SCNVector3(1, 1, 1)

        // Rumble: fires noise rings, or naps when everything is Off.
        let asleep = mode == .off || charging
        rumbleHead.eulerAngles.x = asleep ? 0.35 : CGFloat(sin(t * 3) * 0.05)
        rumbleEye.scale = SCNVector3(1, asleep ? 0.15 : 1, 1)
        rumble.position.y = asleep ? CGFloat(sin(t * 1.5) * 0.01) : CGFloat(abs(sin(t * 6)) * 0.025)

        // The shield.
        dome.isHidden = !shieldUp
        if shieldUp {
            // Adaptive: the shield is faint between blasts and flares up when one hits.
            let hit = blastHit(t)
            dome.opacity = mode == .adaptive ? (hit ? 0.95 : 0.35) : (hit ? 1 : 0.85)
            let s = 1 + 0.02 * sin(t * 5)
            dome.scale = SCNVector3(s, s, s)
        }

        // Noise blasts from Rumble's speaker towards the listener.
        for (i, b) in blasts.enumerated() {
            let f = (t * 0.8 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            let stopAt = shieldUp ? 0.62 : 1.0
            let k = min(f, stopAt)
            b.position = lerp(speakerPos, head, k)
            let sc = 0.7 + k * 0.8
            b.scale = SCNVector3(sc, sc, sc)
            b.isHidden = asleep || (shieldUp && f > stopAt)
        }

        // Sparks where a blast bursts on the shield, or around the case while it charges.
        let impact = lerp(speakerPos, head, 0.62)
        for (i, s) in sparks.enumerated() {
            let a = Double(i) / Double(sparks.count) * .pi * 2
            if shieldUp {
                let f = (t * 0.8).truncatingRemainder(dividingBy: 1 / 3) * 3   // after each blast
                s.position = SCNVector3(impact.x + CGFloat(cos(a) * f * 0.35), impact.y + CGFloat(sin(a) * f * 0.35), impact.z)
                s.opacity = CGFloat(max(0, 1 - f))
            } else if charging {
                let f = (t * 0.9 + Double(i) / 10).truncatingRemainder(dividingBy: 1)
                s.position = SCNVector3(-0.15 + CGFloat(cos(a) * 0.45 * (1 - f)), CGFloat(0.9 - f * 0.55), 0.35 + CGFloat(sin(a) * 0.3 * (1 - f)))
                s.opacity = CGFloat(sin(f * .pi))
            } else {
                s.opacity = 0
            }
        }

        // Lightning from the axe: up to the shield, or down into the case.
        let tip = axeHead.worldPosition
        let target = charging ? SCNVector3(-0.15, 0.42, 0.35) : SCNVector3(head.x - 0.25, 1.72, head.z)
        // Strikes land in time with each blast hitting the shield, or in steady pulses into the case.
        let phase = (t * 0.8).truncatingRemainder(dividingBy: 1 / 3) * 3
        let strike = !reduceMotion && ((shieldUp && phase < 0.35) || (charging && (t * 1.5).truncatingRemainder(dividingBy: 1) < 0.45))
        for (i, seg) in bolt.enumerated() {
            let f0 = Double(i) / Double(bolt.count), f1 = Double(i + 1) / Double(bolt.count)
            var p0 = lerp(tip, target, f0), p1 = lerp(tip, target, f1)
            let jag = (i % 2 == 0 ? 1.0 : -1.0) * 0.08 * sin(t * 30 + Double(i))
            p0.z += CGFloat(jag); p1.z -= CGFloat(jag)
            seg.position = lerp(p0, p1, 0.5)
            let len = sqrt(pow(p1.x - p0.x, 2) + pow(p1.y - p0.y, 2) + pow(p1.z - p0.z, 2))
            (seg.geometry as? SCNBox)?.height = len
            let dir = simd_normalize(SIMD3<Float>(Float(p1.x - p0.x), Float(p1.y - p0.y), Float(p1.z - p0.z)))
            seg.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: dir)
            seg.opacity = strike ? 1 : 0
        }

        // Transparency: the listener's ears glow as the sound comes in.
        earGlow.opacity = mode == .ambient ? CGFloat(0.5 + 0.4 * sin(t * 6)) : mode == .adaptive ? 0.25 : 0

        // Zzz over sleeping Rumble.
        let rh = rumbleHead.worldPosition
        for (i, z) in zs.enumerated() {
            let f = (t * 0.4 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            z.position = SCNVector3(rh.x + CGFloat(f * 0.3), rh.y + 0.3 + CGFloat(f * 0.6), rh.z)
            z.opacity = asleep ? CGFloat(sin(f * .pi)) : 0
        }
        // Music notes from the listener's buds.
        for (i, n) in notes.enumerated() {
            let f = (t * 0.45 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            n.position = SCNVector3(head.x + CGFloat((i % 2 == 0 ? -1 : 1) * (0.25 + f * 0.25)), head.y + 0.3 + CGFloat(f * 0.6), head.z + 0.3)
            n.opacity = charging ? 0 : CGFloat(sin(f * .pi))
        }
    }

    private func blastHit(_ t: Double) -> Bool { (t * 0.8).truncatingRemainder(dividingBy: 1 / 3) * 3 < 0.25 }

    private func lerp(_ a: SCNVector3, _ b: SCNVector3, _ f: Double) -> SCNVector3 {
        SCNVector3(a.x + (b.x - a.x) * CGFloat(f), a.y + (b.y - a.y) * CGFloat(f), a.z + (b.z - a.z) * CGFloat(f))
    }
}

/// Diagnostics: `--toy <dir> <anc|ambient|off|charging>` renders the toy battle as PNG frames.
enum ToyFrames {
    static func runIfRequested() {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--toy"), a.count > i + 2 else { return }
        let mode: ToyBattle.Mode = switch a[i + 2] { case "ambient": .ambient; case "off": .off; case "adaptive": .adaptive; case "charging": .charging; default: .anc }
        let world = ToyBattle(accent: NSColor(srgbRed: 0.05, green: 0.61, blue: 0.61, alpha: 1))
        let r = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        r.scene = world.scene
        r.pointOfView = world.camera
        for f in 0..<60 {
            let t = Double(f) / 15
            world.update(t, mode)
            let img = r.snapshot(atTime: t, with: CGSize(width: 640, height: 380), antialiasingMode: .multisampling4X)
            if let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) {
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: String(format: "%@/f-%03d.png", a[i + 1], f)))
            }
        }
        NSApp.terminate(nil)
    }
}

/// Which illustrated scene sits above the 3D buds.
enum SceneStyle: String, CaseIterable, Identifiable {
    case everyday, thunder
    var id: String { rawValue }
    var title: String { self == .everyday ? "Everyday" : "Thunder Myth" }
}

/// The Thunder Myth scene in the battery card: the toy thunder god, the listener and the frost giant,
/// with the battle following the buds' noise mode and charging state.
struct ThunderScene: View {
    let state: BudsState
    let mode: NoiseMode?
    var animating = true
    @Environment(\.budsTheme) private var theme

    var body: some View {
        let kind = HeroScene.kind(state)
        VStack(spacing: 2) {
            ThunderView(mode: ToyBattle.mode(for: kind, noise: mode), accent: NSColor(theme.accent), playing: animating)
                .frame(height: PanelMetrics.compact ? 104 : 130)
                .overlay(SeasonOverlay(animating: animating))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .allowsHitTesting(false)
            Text(HeroScene.caption(kind, mode))
                .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.3), value: HeroScene.caption(kind, mode))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HeroScene.caption(kind, mode))
    }
}

private struct ThunderView: NSViewRepresentable {
    let mode: ToyBattle.Mode
    let accent: NSColor
    let playing: Bool

    final class Coordinator: NSObject, SCNSceneRendererDelegate {
        var battle: ToyBattle?
        var mode: ToyBattle.Mode = .off
        var accent: NSColor?
        func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
            battle?.update(time, mode)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> SCNView {
        let v = SCNView(frame: .zero, options: nil)
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 30
        v.rendersContinuously = true
        v.delegate = context.coordinator
        return v
    }

    func updateNSView(_ v: SCNView, context: Context) {
        let c = context.coordinator
        if c.battle == nil || c.accent != accent {
            // Rebuild when the accent colour changes, so the lightning and shield match the theme.
            let battle = ToyBattle(accent: accent)
            v.scene = battle.scene
            v.pointOfView = battle.camera
            c.battle = battle
            c.accent = accent
        }
        c.battle?.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        c.mode = mode
        v.isPlaying = playing
    }
}
