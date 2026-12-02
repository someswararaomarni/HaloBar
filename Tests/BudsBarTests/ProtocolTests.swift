import Testing
@testable import BudsBar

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
