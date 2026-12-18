import AppKit
import Foundation
import Testing
@testable import HaloBar

@Suite struct SamsungFramingTests {
    @Test func encodesNoiseControlFrame() {
        // Reference frame from GalaxyBudsClient: ambient sound on Buds3 Pro.
        #expect(SamsungDriver.encode(0x78, [0x02]) == [0xFD, 0x04, 0x00, 0x78, 0x02, 0xB2, 0xA1, 0xDD])
    }

    @Test func decodesSplitFramesAndRejectsBadCRC() {
        var buf: [UInt8] = [0x00, 0xFD, 0x04, 0x00]
        #expect(SamsungDriver.decode(&buf).isEmpty)
        buf += [0x78, 0x02, 0xB2, 0xA1, 0xDD] + [0xFD, 0x04, 0x00, 0x78, 0x02, 0x00, 0x00, 0xDD]
        let frames = SamsungDriver.decode(&buf)
        #expect(frames.count == 1)
        #expect(frames.first?.id == 0x78 && frames.first?.payload == [0x02])
        #expect(buf.isEmpty)
    }

    @Test func parsesExtendedStatus() {
        let d = SamsungDriver(model: .buds3Pro)
        var p = [UInt8](repeating: 0, count: 50)
        p[2] = 80; p[3] = 75; p[6] = 0x12; p[7] = 40; p[9] = 3; p[10] = 0x80; p[11] = 0x21; p[12] = 1
        p[42] = 0x01
        d.handle(0x61, p)
        let s = d.state
        #expect(s.batteryLeft == 80 && s.batteryRight == 75 && s.batteryCase == 40)
        #expect(s.wearLeft == .wearing && s.wearRight == .outOfEar)
        #expect(s.noiseMode == .anc && s.eqPreset == 3 && s.touchLocked == false)
        #expect(s.chargingCase && !s.chargingLeft)
        #expect(s.gestureActions[GestureKey(side: .left, gesture: .hold)] == 2)
    }
}

@Suite struct OppoFramingTests {
    @Test func encodesBatteryRequest() {
        #expect(OppoDriver.encode(cmd: 0x0106, seq: 0, payload: []) == [0xAA, 0x07, 0x00, 0x00, 0x06, 0x01, 0x00, 0x00, 0x00])
    }

    @Test func encodesAncSet() {
        #expect(OppoDriver.encode(cmd: 0x0404, seq: 5, payload: [0x01, 0x01, 0x08])
                == [0xAA, 0x0A, 0x00, 0x00, 0x04, 0x04, 0x05, 0x03, 0x00, 0x01, 0x01, 0x08])
    }

    @Test func decodesBatteryResponse() {
        var buf: [UInt8] = [0xAA, 0x0D, 0x04, 0x00, 0x06, 0x81, 0x01, 0x06, 0x00, 0x00, 0x02, 0x01, 0xC8, 0x02, 0x64]
        let frames = OppoDriver.decode(&buf)
        #expect(frames.count == 1)
        let d = OppoDriver(name: "realme Buds Air8")
        d.handle(frames[0].cmd, frames[0].payload)
        #expect(d.state.batteryLeft == 72 && d.state.chargingLeft)
        #expect(d.state.batteryRight == 100 && !d.state.chargingRight)
    }

    @Test func routesDeviceNamesToTheRightDriver() {
        #expect(OppoDriver.matches("OnePlus Buds 3"))
        #expect(SamsungDriver.Model.detect("OnePlus Buds 3") == nil)
        #expect(SamsungDriver.Model.detect("Galaxy Buds4 Pro (4A2F)") == .buds4Pro)
        #expect(SamsungDriver.Model.detect("Galaxy Buds2 Pro") == .buds2Pro)
    }
}

/// Bytes captured from a real realme Buds Air8 (fw 1.1.0.104) on its "Realme Haydn" RFCOMM channel,
/// including the unrelated 0x03-prefixed packets it sends first.
@Suite struct RealmeAir8CaptureTests {
    static func hex(_ s: String) -> [UInt8] { s.split(separator: " ").compactMap { UInt8($0, radix: 16) } }

    static let capture = hex("""
    03 01 00 03 1C 2C E3 03 02 00 06 6A F5 65 03 A7 EE 03 03 00 03 64 64 FF \
    AA 0F 00 00 06 81 00 08 00 00 03 01 64 02 64 03 00 \
    AA 0F 00 00 04 02 0B 08 00 02 03 01 03 02 03 03 04 \
    AA 12 00 00 0E 05 0C 0B 00 02 01 A6 13 00 00 02 E6 12 00 00 \
    AA 74 00 00 05 81 01 6D 00 00 09 31 2C 31 2C 31 31 31 2C 31 2C 32 2C 31 2E 31 2E 30 2E 31 30 34 2C 31 2C 33 2C 31 2E 31 2E 30 2E 31 30 34 2C 32 2C 31 2C 31 31 31 2C 32 2C 32 2C 31 2E 31 2E 30 2E 31 30 34 2C 32 2C 33 2C 31 2E 31 2E 30 2E 31 30 34 2C 33 2C 31 2C 31 31 31 2C 33 2C 32 2C 37 37 31 37 35 32 31 39 35 2C 33 2C 33 2C 37 37 31 37 35 32 31 39 35 \
    AA 0B 00 00 0C 81 02 04 00 00 01 01 01 \
    AA 31 00 00 08 81 03 2A 00 00 0A 01 01 01 00 01 01 02 01 01 01 03 06 01 01 04 08 01 01 06 00 02 01 01 00 02 01 02 01 02 01 03 06 02 01 04 08 02 01 06 00 \
    AA 0F 00 00 0D 81 04 08 00 00 03 06 00 11 01 18 00 \
    AA 0F 00 00 09 81 05 08 00 00 03 01 03 02 03 03 04 \
    AA 0B 00 00 0C 81 08 04 00 00 04 01 10
    """)

    @Test func parsesEverythingFromRealDevice() {
        let d = OppoDriver(name: "realme Buds Air8")
        // Feed in small chunks, as RFCOMM delivers them.
        var i = 0
        while i < Self.capture.count {
            let end = min(i + 23, Self.capture.count)
            d.receive(Array(Self.capture[i..<end]))
            i = end
        }
        let s = d.state
        #expect(s.batteryLeft == 100 && s.batteryRight == 100)
        #expect(s.batteryCase == nil)
        #expect(s.wearLeft == .wearing && s.wearRight == .wearing)
        #expect(s.noiseMode == .off)
        #expect(s.firmware == "1.1.0.104")
        #expect(s.multipoint == true && s.gameMode == false && s.hiResAudio == false)
        #expect(s.gestureActions[GestureKey(side: .left, gesture: .doubleTap)] == 0x01)
        #expect(s.gestureActions[GestureKey(side: .right, gesture: .tripleTap)] == 0x06)
        #expect(s.gestureActions[GestureKey(side: .left, gesture: .hold)] == 0x08)

        // Everything the Air8 reported becomes visible; nothing else.
        let c = d.capabilities
        #expect(c.noiseModes == [.off, .anc, .ambient, .adaptive])
        #expect(c.ancLevels.count == 3)
        #expect(c.gestures == [.doubleTap, .tripleTap, .hold])
        #expect(c.gameMode && c.hiResAudio && c.multipoint)
        #expect(!c.linkedDevices)   // the multipoint list wasn't part of this capture
    }

    @Test func showsNothingBeforeTheBudsReport() {
        let c = OppoDriver(name: "realme Buds T110").capabilities
        #expect(c.noiseModes.isEmpty && c.gestures.isEmpty && !c.gameMode && !c.multipoint && !c.hiResAudio)
        #expect(c.findBuds)
    }
}

@Suite struct RealmeLinkedDevicesTests {
    @Test func parsesMultipointListFromRealAir8() {
        // Payload of the 0x8112 reply captured from a Realme Buds Air8 connected to a phone and a Mac.
        let p = RealmeAir8CaptureTests.hex("""
        00 03 11 24 55 1C EF 48 13 02 00 10 53 6F 6D 27 73 20 53 32 34 20 55 6C 74 72 61 00 \
        F0 F2 A9 C4 CA 68 23 02 01 20 53 6F 6D 65 73 77 61 72 61 52 61 6F 20 E0 A4 95 E0 A4 BE 20 4D 61 63 42 6F 6F 6B 20 41 69 72 00 \
        8C 03 E4 12 74 48 16 00 00 13 4F 6E 65 50 6C 75 73 20 4E 6F 72 64 20 32 54 20 35 47 00
        """)
        let list = OppoDriver.parseLinkedDevices(p)
        #expect(list.count == 3)
        #expect(list[0].name == "Som's S24 Ultra" && list[0].connected && !list[0].active)
        #expect(list[1].name == "SomeswaraRao का MacBook Air" && list[1].connected && list[1].active)
        #expect(list[1].address == "68:CA:C4:A9:F2:F0")
        #expect(list[2].name == "OnePlus Nord 2T 5G" && !list[2].connected)
    }
}

@Suite struct ModelDetectionTests {
    @Test func samsungSupportedModels() {
        let cases: [(String, SamsungDriver.Model?)] = [
            ("Galaxy Buds2", .buds2), ("Galaxy Buds2 Pro", .buds2Pro), ("Galaxy Buds FE", .budsFE),
            ("Galaxy Buds3", .buds3), ("Galaxy Buds3 Pro", .buds3Pro), ("Galaxy Buds4", .buds4),
            ("Galaxy Buds4 Pro (4A2F)", .buds4Pro),
            ("SomeswaraRao's Buds4 Pro", .buds4Pro),
            ("Alex's Buds3 Pro", .buds3Pro),
            ("Alex's Buds FE", .budsFE),
            // Older generations use a different (legacy) protocol and are not supported yet.
            ("Galaxy Buds", nil), ("Galaxy Buds+", nil), ("Galaxy Buds Live", nil), ("Galaxy Buds Pro", nil),
        ]
        for (name, expected) in cases { #expect(SamsungDriver.Model.detect(name) == expected, "\(name)") }
    }

    @Test func oppoFamilyNames() {
        for name in ["realme Buds Air8", "realme Buds T300", "realme Buds Air 7 Pro", "OnePlus Buds 3",
                     "OnePlus Nord Buds 2", "OnePlus Buds Pro 2", "OPPO Enco Air3", "OPPO Enco X2"] {
            #expect(OppoDriver.matches(name), "\(name)")
            #expect(SamsungDriver.Model.detect(name) == nil, "\(name)")
        }
        #expect(OppoDriver(name: "OnePlus Buds 3").brand == .oneplus)
        #expect(ThemeBrand.of(family: .oppo, name: "OnePlus Buds 3") == .oneplus)
        #expect(ThemeBrand.of(family: .oppo, name: "realme Buds Air8") == .realme)
    }
}

@Suite struct SamsungFeatureTableTests {
    @Test func perModelFeaturesMatchSpecs() {
        func caps(_ m: SamsungDriver.Model) -> Capabilities { SamsungDriver(model: m).capabilities }
        #expect(caps(.buds4Pro).noiseModes.contains(.adaptive))
        #expect(caps(.buds4).noiseModes.contains(.adaptive))
        #expect(!caps(.buds3Pro).noiseModes.contains(.adaptive))
        #expect(caps(.budsFE).ancLevels.count == 2 && caps(.buds3FE).ancLevels.count == 2)
        #expect(caps(.buds3Pro).ancLevels.isEmpty)
        #expect(!caps(.buds4).touchLock && !caps(.buds4Pro).touchLock && caps(.buds3Pro).touchLock)
        #expect(!caps(.buds4Pro).outsideDoubleTap && caps(.buds4).outsideDoubleTap)
        #expect(!caps(.budsFE).gameMode && caps(.buds2).gameMode)
        #expect(caps(.buds2Pro).detectConversations && !caps(.buds3).detectConversations)
        #expect(caps(.buds4Pro).ambientVolumeMax == 4 && caps(.buds2).ambientVolumeMax == 2 && caps(.buds3Pro).ambientVolumeMax == 0)
        #expect(SamsungDriver.Model.detect("Galaxy Buds3 FE") == .buds3FE)
    }
}

@Suite struct NoiseDetectionTests {
    @Test func recognisesNoiseNames() {
        for n in ["Noise Buds VS102 Plus", "Buds VS102 Plus", "Noise Air Buds Pro 3", "VS104"] {
            #expect(NoiseDriver.matches(n), "\(n)")
            #expect(!OppoDriver.matches(n) && SamsungDriver.Model.detect(n) == nil, "\(n)")
        }
        #expect(!NoiseDriver.matches("realme Buds Air8") && !NoiseDriver.matches("Galaxy Buds4 Pro"))
        #expect(NoiseDriver(name: "Noise Buds VS102 Plus").capabilities.noiseModes.isEmpty)
        #expect(ThemeBrand.of(family: .noise, name: nil) == .noise)
    }
}

@Suite struct SonyProtocolTests {
    let hex = RealmeAir8CaptureTests.hex
    @Test func framesMatchGadgetbridgeExamples() {
        #expect(SonyDriver.encode(kind: .command1, seq: 0, payload: [0x00, 0x00]) == hex("3E 0C 00 00 00 00 02 00 00 0E 3C"))
        #expect(SonyDriver.encode(kind: .command1, seq: 0, payload: [0x10, 0x00]) == hex("3E 0C 00 00 00 00 02 10 00 1E 3C"))
        #expect(SonyDriver.encode(kind: .command1, seq: 0, payload: [0x22, 0x00]) == hex("3E 0C 00 00 00 00 02 22 00 30 3C"))
        #expect(SonyDriver.encode(kind: .ack, seq: 1, payload: []) == hex("3E 01 01 00 00 00 00 02 3C"))
    }

    @Test func escapesAndDecodesRoundTrip() {
        let payload: [UInt8] = [0x67, 0x3C, 0x3D, 0x3E]
        let frame = SonyDriver.encode(kind: .command1, seq: 1, payload: payload)
        #expect(!frame.dropFirst().dropLast().contains(0x3C) && !frame.dropFirst().dropLast().contains(0x3E))
        var buf = [0x00] + frame
        let msgs = SonyDriver.decode(&buf)
        #expect(msgs.count == 1 && msgs[0].payload == payload && msgs[0].seq == 1)
    }

    @Test func parsesBatteryAndAmbientV2() {
        let d = SonyDriver(model: .wf1000xm5)
        d.handle([0x01, 0, 0, 0, 0, 0, 0, 0])        // init reply, 8 bytes = V2
        d.handle([0x23, 0x09, 80, 0x00, 75, 0x01])   // dual battery
        d.handle([0x23, 0x0A, 40, 0x01])             // case
        d.handle([0x67, 0x15, 0x01, 0x01, 0x01, 0x00, 0x0C])  // ambient on, level 12
        let s = d.state
        #expect(s.batteryLeft == 80 && s.batteryRight == 75 && s.chargingRight && s.batteryCase == 40 && s.chargingCase)
        #expect(s.noiseMode == .ambient && s.ambientVolume == 12)
    }

    @Test func detectsModels() {
        #expect(SonyDriver.Model.detect("WH-1000XM4") == .wh1000xm4)
        #expect(SonyDriver.Model.detect("LE_WF-1000XM5") == .wf1000xm5)
        #expect(SonyDriver.Model.detect("LinkBuds S") == .linkBudsS)
        #expect(SonyDriver.Model.detect("LinkBuds") == .linkBuds)
        #expect(SonyDriver(model: .wfc500).capabilities.noiseModes.isEmpty)
        #expect(!SonyDriver(model: .wh1000xm6).capabilities.eqPresets.isEmpty == false)
    }
}

@Suite struct SoundcoreProtocolTests {
    let hex = RealmeAir8CaptureTests.hex
    @Test func framesMatchOpenSCQ30Examples() {
        #expect(SoundcoreDriver.encode((0x01, 0x01)) == hex("08 EE 00 00 00 01 01 0A 00 02"))
        #expect(SoundcoreDriver.encode((0x06, 0x81), [0x02, 0x00, 0x01, 0x00]) == hex("08 EE 00 00 00 06 81 0E 00 02 00 01 00 8E"))
    }

    @Test func parsesBatteryChargingAndFirmware() {
        let d = SoundcoreDriver(name: "Soundcore Liberty Air 2 Pro")
        var buf = hex("09 FF 00 00 01 01 03 0C 00 03 04 20") + hex("09 FF 00 00 01 01 04 0C 00 01 00 1B")
            + hex("09 FF 00 00 01 01 05 24 00 31 32 2E 33 34 32 33 2E 34 35 30 31 32 33 34 35 36 37 38 39 41 42 43 44 45 46 C9")
        for (cmd, body) in SoundcoreDriver.decode(&buf) { d.handle(cmd, body) }
        #expect(d.state.batteryLeft == 60 && d.state.batteryRight == 80)
        #expect(d.state.chargingLeft && !d.state.chargingRight)
        #expect(d.state.firmware == "12.34")
        #expect(d.capabilities.noiseModes == [.off, .anc, .ambient])
    }

    @Test func detection() {
        #expect(SoundcoreDriver.matches("Soundcore Life Q30") && SoundcoreDriver.matches("Liberty 4 NC"))
        #expect(!SoundcoreDriver.matches("realme Buds Air8") && SonyDriver.Model.detect("Soundcore Life Q30") == nil)
        #expect(SoundcoreDriver(name: "Soundcore Life Note 3S").capabilities.noiseModes.isEmpty)
    }
}

@Suite struct NothingProtocolTests {
    @Test func crcIsModbus() {
        #expect(NothingDriver.crc16(Array("123456789".utf8)) == 0x4B37)   // CRC-16/MODBUS check value
    }

    @Test func roundTripAndBattery() {
        let d = NothingDriver(model: .cmfBuds2Plus)
        // Device reply: battery (wire 0x6001 -> 0xE001), 3 entries: left 80 charging, right 70, case 50.
        var buf = NothingDriver.encode(control: 0x0120, command: 0x6001, fsn: 0, payload: [3, 0x02, 0x80 | 80, 0x03, 70, 0x04, 50])
        for (cmd, p) in NothingDriver.decode(&buf) { d.handle(cmd, p) }
        #expect(d.state.batteryLeft == 80 && d.state.chargingLeft && d.state.batteryRight == 70 && d.state.batteryCase == 50)
        var buf2 = NothingDriver.encode(control: 0x0120, command: 0x401E, fsn: 0, payload: [0x01, 0x07, 0x00])
        for (cmd, p) in NothingDriver.decode(&buf2) { d.handle(cmd, p) }
        #expect(d.state.noiseMode == .ambient)
    }

    @Test func perModelFeatures() {
        #expect(NothingDriver.Model.detect("Nothing ear (1)") == .ear1 && NothingDriver.Model.detect("Ear (2)") == .ear2)
        #expect(NothingDriver.Model.detect("CMF Buds 2 Plus") == .cmfBuds2Plus && NothingDriver.Model.detect("CMF Buds 2") == .cmfBuds2)
        #expect(!NothingDriver(model: .earA).capabilities.noiseModes.contains(.ambient))
        #expect(NothingDriver(model: .cmfBuds2Plus).capabilities.noiseModes.contains(.adaptive))
        #expect(NothingDriver(model: .ear1).capabilities.eqPresets.isEmpty && NothingDriver(model: .cmfBuds2).capabilities.eqPresets.count == 6)
    }
}

@Suite struct HuaweiProtocolTests {
    @Test func crcAndFrame() {
        #expect(SamsungDriver.crc16(Array("123456789".utf8)) == 0x31C3)    // CRC-16/XMODEM check value
        let f = HuaweiDriver.encode((0x01, 0x08), [(1, []), (2, []), (3, [])])
        #expect(Array(f.prefix(12)) == RealmeAir8CaptureTests.hex("5A 00 09 00 01 08 01 00 02 00 03 00") && f.count == 14)
    }

    @Test func parsesBatteryAndAnc() {
        let d = HuaweiDriver(name: "HUAWEI FreeBuds 5i")
        #expect(d.capabilities.noiseModes.isEmpty)   // nothing shown until the buds answer
        var buf = HuaweiDriver.encode((0x01, 0x08), [(1, [70]), (2, [80, 60, 90]), (3, [0x00, 0x00, 0x01])])
            + HuaweiDriver.encode((0x2B, 0x2A), [(1, [2, 1])])
        for (cmd, t) in HuaweiDriver.decode(&buf) { d.handle(cmd, t) }
        #expect(d.state.batteryLeft == 80 && d.state.batteryRight == 60 && d.state.batteryCase == 90 && d.state.chargingCase)
        #expect(d.state.noiseMode == .anc && d.state.ancLevel == 2 && d.capabilities.ancLevels.count == 3)
        #expect(HuaweiDriver.matches("HUAWEI FreeBuds Pro 3") && !HuaweiDriver.matches("realme Buds Air8"))
    }
}

@Suite struct PixelProtocolTests {
    @Test func parsesFastPairBattery() {
        let d = PixelDriver(name: "Pixel Buds Pro 2")
        var buf: [UInt8] = [0x03, 0x03, 0x00, 0x03, 0xD5, 0xE4, 0x3C]   // left 85% charging, right in case, case 60%
        for (g, c, data) in PixelDriver.decode(&buf) { d.handle(g, c, data) }
        #expect(d.state.batteryLeft == 85 && d.state.chargingLeft)
        #expect(d.state.batteryRight == nil && d.state.wearRight == .inCase)
        #expect(d.state.batteryCase == 60)
        #expect(PixelDriver.matches("Pixel Buds A-Series") && !PixelDriver.matches("Galaxy Buds4 Pro"))
    }
}

final class CaptureTransport: BudsTransport {
    var written: [[UInt8]] = []
    var connected = false
    func write(_ bytes: [UInt8]) { written.append(bytes) }
    func log(_ message: String) {}
    func handshakeSucceeded() { connected = true }
}

@Suite struct RedmiTests {
    @Test func saferPlusTablesMatchTheSpec() {
        #expect(RedmiAuth.expTab[1] == 45 && RedmiAuth.expTab[128] == 0 && RedmiAuth.logTab[45] == 1 && RedmiAuth.logTab[0] == 128)
        // First SAFER+ key bias vector (B2), as published with the cipher.
        #expect(Array(RedmiAuth.bias[0].prefix(8)) == [0x46, 0x97, 0xB1, 0xBA, 0xA3, 0xB7, 0x10, 0x0A])
        let r1 = RedmiAuth.response(to: Array(0..<16))
        #expect(r1.count == 16 && r1 == RedmiAuth.response(to: Array(0..<16)) && r1 != RedmiAuth.response(to: Array(1...16)))
    }

    @Test func handshakeAndBattery() {
        let d = RedmiDriver(name: "Redmi Buds 5 Pro")
        let t = CaptureTransport()
        d.transport = t
        d.start()
        #expect(t.written.first?.prefix(5) == [0xFE, 0xDC, 0xBA, 0xC4, 0x50])
        // Buds send their own challenge (an earbuds request, type 0xC0) -> we answer as a response.
        let challenge = [UInt8](repeating: 0x5A, count: 16)
        d.receive(RedmiDriver.encode(type: 0xC0, op: 0x50, seq: 9, payload: [0x01] + challenge))
        let answer = t.written.last!
        #expect(answer[3] == 0x04 && answer[4] == 0x50 && Array(answer[10..<26]) == RedmiAuth.response(to: challenge))
        #expect(t.connected)
        // Battery pushed in a status report: left 80 charging, right 70, case unknown.
        d.receive(RedmiDriver.encode(type: 0xC7, op: 0x0E, seq: 3, payload: [0x04, 0x00, 0x80 | 80, 70, 0xFF]))
        #expect(d.state.batteryLeft == 80 && d.state.chargingLeft && d.state.batteryRight == 70 && d.state.batteryCase == nil)
        #expect(RedmiDriver.matches("Redmi Buds 6 Pro") && !RedmiDriver(name: "Redmi Buds 6 Active").hasANC)
    }
}

@Suite struct RedmiBuds5CCaptureTests {
    @Test func parsesRealDeviceInfo() {
        // GET_DEVICE_INFO reply captured from a real Redmi Buds 5C after a successful handshake.
        let d = RedmiDriver(name: "Redmi Buds 5C")
        let payload = RealmeAir8CaptureTests.hex("""
        0E 00 52 65 64 6D 69 20 42 75 64 73 20 35 43 03 01 10 47 05 03 27 17 50 8C 02 04 00 02 05 00 \
        04 07 E3 E2 48 02 08 00 02 09 00 02 0A 01
        """)
        d.handle(0x04, 0x02, 0x05, payload)
        #expect(d.state.firmware == "1.0.4.7")
        #expect(d.state.batteryLeft == 99 && d.state.chargingLeft && d.state.batteryRight == 98 && d.state.batteryCase == 72)
        // Noise-mode notification it sent: mode 1 (ANC), strength 0 (Balanced).
        d.handle(0xC7, 0xF4, 0x06, [0x04, 0x00, 0x0B, 0x01, 0x00])
        #expect(d.state.noiseMode == .anc && d.state.ancLevel == 0)
    }
}

@Suite struct JBLCaptureTests {
    @Test func parsesRealTune770NCReplies() {
        // Replies captured from a real JBL TUNE770NC (Airoha AB156x) on its Airoha_APP channel.
        let d = JBLDriver(name: "JBL TUNE770NC")
        #expect(JBLDriver.frame(0x0CD6, [0x00]) == RealmeAir8CaptureTests.hex("05 5A 03 00 D6 0C 00"))
        var buf = RealmeAir8CaptureTests.hex("05 5B 03 00 D6 0C 00 05 5D 05 00 D6 0C 00 00 5A 05 5C 06 00 01 09 05 00 00 01")
            + [0x05, 0x5B, 0x0E, 0x00, 0x08, 0x1E, 0x00] + Array("ab156x_evb".utf8) + [0x00]
        for (t, id, p) in JBLDriver.decode(&buf) { d.handle(t, id, p) }
        #expect(d.state.batteryLeft == 90)
        #expect(d.state.firmware?.hasPrefix("ab156x_evb") == true)
        #expect(JBLDriver.matches("JBL TUNE770NC") && !JBLDriver.matches("realme Buds Air8"))
    }
}

@Suite struct HeadphoneDetectionTests {
    @Test func overEarModelsUseTheHeadsetLayout() {
        #expect(JBLDriver(name: "JBL TUNE770NC").isHeadphones)
        #expect(!JBLDriver(name: "JBL Tune Buds").isHeadphones && !JBLDriver(name: "JBL Live Pro 2").isHeadphones)
        #expect(SonyDriver(model: .wh1000xm5).isHeadphones && !SonyDriver(model: .wf1000xm5).isHeadphones)
        #expect(SoundcoreDriver(name: "Soundcore Life Q30").isHeadphones && !SoundcoreDriver(name: "Soundcore Liberty 4 NC").isHeadphones)
        #expect(HuaweiDriver(name: "HUAWEI FreeBuds Studio").isHeadphones && !RedmiDriver(name: "Redmi Buds 5C").isHeadphones)
        #expect(JBLDriver(name: "JBL TUNE770NC").defaultLook.headphones)
    }
}

@Suite struct JBLNoiseControlTests {
    @Test func readsAndSetsModesLikeTheRealTune770NC() {
        let d = JBLDriver(name: "JBL TUNE770NC")
        let t = CaptureTransport()
        d.transport = t
        #expect(d.capabilities.noiseModes.isEmpty)   // nothing until the headset answers
        // Replies captured from a real Tune 770NC.
        var buf = RealmeAir8CaptureTests.hex("05 5B 08 00 01 09 05 00 00 01 00 00")
        for (ty, id, p) in JBLDriver.decode(&buf) { d.handle(ty, id, p) }
        #expect(d.state.noiseMode == .anc && d.capabilities.noiseModes == [.off, .anc, .ambient])
        d.setNoiseMode(.ambient)
        #expect(t.written.last == RealmeAir8CaptureTests.hex("05 5A 05 00 06 0E 00 0A 0A"))
        d.setNoiseMode(.off)
        #expect(t.written.last == RealmeAir8CaptureTests.hex("05 5A 04 00 06 0E 00 0B"))
        var push = RealmeAir8CaptureTests.hex("05 5C 06 00 01 09 05 00 00 00")   // mode changed on the headset
        for (ty, id, p) in JBLDriver.decode(&push) { d.handle(ty, id, p) }
        #expect(d.state.noiseMode == .off)
    }
}

@Suite struct JBLSettingsTests {
    @Test func readsAndWritesSettingsLikeTheRealTune770NC() {
        let d = JBLDriver(name: "JBL TUNE770NC")
        let t = CaptureTransport()
        d.transport = t
        // Read replies captured from a real Tune 770NC.
        var buf = RealmeAir8CaptureTests.hex("""
        05 5B 06 00 01 09 00 00 00 03 \
        05 5B 11 00 01 11 00 00 00 00 01 35 00 96 00 00 00 FA 00 00 00 \
        05 5B 06 00 83 2C 00 07 00 01 \
        05 5B 0D 00 83 2C 00 01 00 01 00 08 07 01 00 08 07 \
        05 5B 04 00 14 00 00 01
        """)
        for (ty, id, p) in JBLDriver.decode(&buf) { d.handle(ty, id, p) }
        let s = d.state, c = d.capabilities
        #expect(s.eqPreset == 3 && c.eqPresets.map(\.id) == [0, 1, 3])
        #expect(s.gameMode == false && s.sidetone == true && s.autoPowerOff == true && s.volumeLimit == true)
        #expect(c.gameMode && c.sidetone && c.volumeLimit && c.autoPowerOff)
        d.setEqualizer(0)
        #expect(t.written.last == RealmeAir8CaptureTests.hex("05 5A 05 00 00 09 00 00 00"))
        d.setToggle(.volumeLimit, false)
        #expect(t.written.last == RealmeAir8CaptureTests.hex("05 5A 03 00 15 00 00"))
    }
}

@Test func updaterVersionCompare() {
    #expect(Updater.isNewer("1.6.0", than: "1.5.3"))
    #expect(Updater.isNewer("1.10.0", than: "1.9.9"))
    #expect(!Updater.isNewer("1.5.3", than: "1.5.3"))
    #expect(!Updater.isNewer("1.5", than: "1.5.0"))
    #expect(!Updater.isNewer("1.4.9", than: "1.5.0"))
}

@Test func updaterParsesRelease() {
    let json = #"{"tag_name":"v1.6.0","html_url":"https://github.com/x/HaloBar/releases/tag/v1.6.0","assets":[{"browser_download_url":"https://github.com/x/HaloBar/releases/download/v1.6.0/HaloBar-1.6.0.zip"}]}"#
    let r = Updater.parse(Data(json.utf8))
    #expect(r?.version == "1.6.0")
    #expect(r?.zipURL.lastPathComponent == "HaloBar-1.6.0.zip")
}

@Test func batteryHealthFromDrain() {
    let t0 = Date(timeIntervalSince1970: 0)
    // Two hours of listening, a sample every 10 minutes: left loses 2 %, right 1 % per sample.
    let samples = (0...12).map { i in
        BatteryHistory.Sample(t: t0.addingTimeInterval(Double(i) * 600), l: 100 - 2 * i, r: 100 - i, c: 50)
    }
    let h = BatteryHistory.health(samples)
    #expect(abs((h.leftRate ?? 0) - 12) < 0.01)
    #expect(abs((h.rightRate ?? 0) - 6) < 0.01)
    #expect(h.weakerSide == "Left")
    #expect(abs((h.fullChargeHours ?? 0) - 100.0 / 12) < 0.01)
}

@Test func batteryHealthIgnoresChargingAndGaps() {
    let t0 = Date(timeIntervalSince1970: 0)
    let samples = [
        BatteryHistory.Sample(t: t0, l: 50, r: 50, cl: true, cr: true),
        BatteryHistory.Sample(t: t0.addingTimeInterval(600), l: 40, r: 40, cl: true, cr: true),
        BatteryHistory.Sample(t: t0.addingTimeInterval(7200), l: 10, r: 10),   // 2 h gap: not counted
    ]
    #expect(BatteryHistory.health(samples).fullChargeHours == nil)
}

@Test func customAccentPairs() {
    let dark = AccentColors.from(0x1A237E)       // deep blue: white text, lifted for Dark Mode
    #expect(dark.onLight == 0xFFFFFF)
    #expect(dark.dark != dark.light)
    let pale = AccentColors.from(0xFFEB3B)       // yellow: dark text
    #expect(pale.onLight == 0x111111)
}

@Test func menuBarRingDraws() {
    let image = MenuBarStyle.ring(level: 60, charging: false)
    #expect(image.size == NSSize(width: 18, height: 18))
    #expect(image.cgImage(forProposedRect: nil, context: nil, hints: nil) != nil)
}

@Test func whatsNewShowsOnlyNewerReleases() {
    #expect(Tour.whatsNew(since: "1.6.1", upTo: "1.7.0").map(\.title).first == "All your devices' batteries")
    #expect(Tour.whatsNew(since: "1.5.3", upTo: "1.7.0").count == 9)
    #expect(Tour.whatsNew(since: "1.7.0", upTo: "1.7.0").isEmpty)
    #expect(Tour.whatsNew(since: "1.7.0", upTo: "1.7.1").count == 5)
    #expect(Tour.whatsNew(since: "1.7.0", upTo: "1.7.1").first?.title == "Find by signal")
    #expect(Tour.whatsNew(since: "1.7.1", upTo: "1.7.2").count == 3)
    #expect(Tour.whatsNew(since: "1.7.2", upTo: "1.8.0").count == 5)
    #expect(Tour.whatsNew(since: "1.8.0", upTo: "1.8.1").count == 2)
    #expect(Tour.whatsNew(since: "1.6.0", upTo: "1.6.1").count == 3)
}

@Test func parsesConnectedBluetoothBatteries() {
    let json = #"""
    {"SPBluetoothDataType":[{"device_connected":[
      {"Som's AirPods Pro":{"device_address":"AA:BB:CC:DD:EE:01","device_minorType":"Headphones",
        "device_batteryLevelLeft":"80%","device_batteryLevelRight":"75%","device_batteryLevelCase":"40%"}},
      {"Magic Mouse":{"device_address":"AA:BB:CC:DD:EE:02","device_minorType":"Mouse","device_batteryLevelMain":"55%"}},
      {"realme Buds Air8":{"device_address":"60:55:56:F9:83:DD","device_minorType":"Headset"}}
    ]}]}
    """#
    let d = MacDevices.parseSystemProfiler(Data(json.utf8))
    #expect(d.count == 2)
    let pods = d.first { $0.name.contains("AirPods") }
    #expect(pods?.levels.map(\.percent) == [80, 75, 40])
    #expect(pods?.symbol == "airpods.pro")
    #expect(d.first { $0.name == "Magic Mouse" }?.symbol == "magicmouse")
    let merged = MacDevices.merge(bt: d, hid: [.init(name: "Magic Mouse", address: "AA:BB:CC:DD:EE:02", kind: "Mouse",
                                                       levels: [("", 55)], charging: true)])
    #expect(merged.count == 2)
    #expect(merged.first { $0.name == "Magic Mouse" }?.charging == true)
}

@Test func forecastFromRecentDrain() {
    let now = Date(timeIntervalSince1970: 100_000)
    // Last hour: 10 % per hour.
    let samples = (0...6).map { i in
        BatteryHistory.Sample(t: now.addingTimeInterval(Double(i - 6) * 600), l: 60 - Int(Double(i) * 10 / 6), r: 70)
    }
    let until = BatteryHistory.forecast(samples, level: 50, now: now, fallbackRate: nil)
    #expect(until.map { abs($0.timeIntervalSince(now) / 3600 - 4.5) < 0.3 } == true)   // 45 % left at 10 %/h
    #expect(BatteryHistory.forecast([], level: 50, now: now, fallbackRate: nil) == nil)
    #expect(BatteryHistory.forecast([], level: 50, now: now, fallbackRate: 15)
        .map { abs($0.timeIntervalSince(now) / 3600 - 3) < 0.01 } == true)
    #expect(BatteryHistory.duration(3 * 3600 + 20 * 60) == "3 h 20 min")
}

@Test func radarReadsConnectedDeviceRSSI() {
    let json = #"{"SPBluetoothDataType":[{"device_connected":[{"realme Buds Air8":{"device_address":"60:55:56:F9:83:DD","device_rssi":"-61"}}],"device_not_connected":[{"JBL":{"device_address":"84:D3:52:7C:E9:3A","device_rssi":"-35"}}]}]}"#
    #expect(SignalTracker.parseRSSI(Data(json.utf8), address: "60:55:56:F9:83:DD") == -61)
    #expect(SignalTracker.parseRSSI(Data(json.utf8), address: "84:D3:52:7C:E9:3A") == nil)   // not connected
    #expect(SignalTracker.label(-45) == "Very close")
    #expect(SignalTracker.label(-80) == "Further away")
}

@Test func heroScenePicksFromBudsState() {
    let s = BudsState()
    s.wearLeft = .wearing; s.wearRight = .wearing; s.chargingCase = true
    #expect(HeroScene.kind(s) == .listening)
    s.wearLeft = .inCase; s.wearRight = .inCase; s.chargingLeft = true; s.chargingRight = true
    #expect(HeroScene.kind(s) == .budsInCase)
    s.wearLeft = .outOfEar; s.wearRight = .outOfEar; s.chargingLeft = false; s.chargingRight = false
    #expect(HeroScene.kind(s) == .caseCable)
    s.wearLeft = .wearing; s.wearRight = .inCase; s.chargingRight = true
    #expect(HeroScene.kind(s) == .oneCharging(left: false))
    let unknown = BudsState()
    unknown.chargingCase = true   // no wear info: assume they're being listened to
    #expect(HeroScene.kind(unknown) == .listening)
}

@Test func thunderMythFollowsBudsState() {
    #expect(ToyBattle.mode(for: .listening, noise: .anc) == .anc)
    #expect(ToyBattle.mode(for: .listening, noise: .ambient) == .ambient)
    #expect(ToyBattle.mode(for: .listening, noise: .adaptive) == .adaptive)
    #expect(ToyBattle.mode(for: .listening, noise: nil) == .off)
    #expect(ToyBattle.mode(for: .budsInCase, noise: .anc) == .charging)
    #expect(ToyBattle.mode(for: .oneCharging(left: true), noise: .anc) == .charging)
}

@Test func audioDeviceMatchesBudsAddress() {
    #expect(BluetoothLink.matches(uid: "FC-6E-83-4B-21-57:output", address: "fc-6e-83-4b-21-57"))
    #expect(BluetoothLink.matches(uid: "FC-6E-83-4B-21-57:input", address: "fc:6e:83:4b:21:57"))
    #expect(!BluetoothLink.matches(uid: "40-72-18-1F-02-D5:output", address: "fc-6e-83-4b-21-57"))
    #expect(!BluetoothLink.matches(uid: "BuiltInSpeakerDevice", address: "fc-6e-83-4b-21-57"))
    #expect(!BluetoothLink.matches(uid: "", address: ""))
}

@Test func autoSwitchLeavesBudsSentToPhone() {
    // #expect can't call a mutating method directly.
    func blocks(_ hold: inout PhoneHold, _ id: String, _ connected: Bool) -> Bool { hold.blocks(id, isConnected: connected) }
    var h = PhoneHold()
    do { let b = blocks(&h, "a", false); #expect(!b) }
    h.hold("a")
    do { let b = blocks(&h, "a", true); #expect(b) }     // still letting go
    do { let b = blocks(&h, "a", false); #expect(b) }
    do { let b = blocks(&h, "a", false); #expect(b) }    // quiet periods and new sounds don't end it
    do { let b = blocks(&h, "b", false); #expect(!b) }   // other buds aren't affected
    do { let b = blocks(&h, "a", true); #expect(!b) }    // back on this Mac
    do { let b = blocks(&h, "a", false); #expect(!b) }
    h.hold("a"); h.release("b")
    do { let b = blocks(&h, "a", false); #expect(b) }
    h.release("a")                                // the user pressed Connect
    do { let b = blocks(&h, "a", false); #expect(!b) }
    var restored = PhoneHold(id: "a")             // survives a relaunch
    do { let b = blocks(&restored, "a", false); #expect(b) }
    do { let b = blocks(&restored, "a", true); #expect(!b) }
}
