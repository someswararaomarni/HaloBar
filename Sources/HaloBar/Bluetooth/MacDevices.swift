import Foundation
import IOKit
import Observation

/// Every Bluetooth device connected to this Mac that reports a battery level: Magic Keyboard, Mouse and
/// Trackpad and other HID accessories (from the IORegistry), and AirPods, Beats and other headsets
/// (from the Bluetooth section of system_profiler). Read only while the panel is open.
@Observable
final class MacDevices {
    static let shared = MacDevices()

    struct Device: Identifiable, Equatable {
        var id: String { address ?? name }
        let name: String
        let address: String?
        let kind: String
        var levels: [(label: String, percent: Int)]
        var charging = false

        var symbol: String {
            let k = kind.lowercased(), n = name.lowercased()
            if n.contains("airpods max") { return "airpods.max" }
            if n.contains("airpods pro") { return "airpods.pro" }
            if n.contains("airpods") { return "airpods" }
            if n.contains("beats") { return "beats.headphones" }
            if k.contains("keyboard") { return "keyboard" }
            if k.contains("trackpad") || n.contains("trackpad") { return "rectangle.and.hand.point.up.left" }
            if k.contains("mouse") { return "magicmouse" }
            if k.contains("game") || k.contains("joystick") { return "gamecontroller" }
            if k.contains("headset") || k.contains("headphones") || k.contains("speaker") { return "headphones" }
            return "dot.radiowaves.left.and.right"
        }

        static func == (a: Device, b: Device) -> Bool {
            a.id == b.id && a.charging == b.charging && a.levels.map(\.percent) == b.levels.map(\.percent)
        }
    }

    private(set) var devices: [Device] = []
    private(set) var loaded = false
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var busy = false

    /// Refresh now and every 60 s while the panel is visible.
    func setActive(_ on: Bool) {
        timer?.invalidate()
        timer = nil
        guard on else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func refresh() {
        guard !busy else { return }
        busy = true
        DispatchQueue.global(qos: .utility).async {
            let hid = Self.readHID()
            let bt = Self.readSystemProfiler()
            let merged = Self.merge(bt: bt, hid: hid)
            DispatchQueue.main.async {
                if merged != self.devices { self.devices = merged }
                self.loaded = true
                self.busy = false
            }
        }
    }

    // MARK: Sources

    /// Apple and other HID accessories publish BatteryPercent on AppleDeviceManagementHIDEventService.
    static func readHID() -> [Device] {
        var out: [Device] = []
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleDeviceManagementHIDEventService"),
                                           &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            func prop(_ key: String) -> Any? {
                IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
            }
            guard let percent = prop("BatteryPercent") as? Int, let name = prop("Product") as? String else { continue }
            let address = (prop("DeviceAddress") as? String)?.replacingOccurrences(of: "-", with: ":").uppercased()
            let flags = prop("BatteryStatusFlags") as? Int ?? 0
            let kind = name.lowercased().contains("keyboard") ? "Keyboard"
                : name.lowercased().contains("trackpad") ? "Trackpad" : name.lowercased().contains("mouse") ? "Mouse" : "Accessory"
            out.append(Device(name: name, address: address, kind: kind, levels: [("", percent)], charging: flags & 0x02 != 0))
        }
        return out
    }

    static func readSystemProfiler() -> [Device] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        p.arguments = ["SPBluetoothDataType", "-json", "-detailLevel", "basic"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return parseSystemProfiler(data)
    }

    /// Connected devices from `system_profiler SPBluetoothDataType -json`, keeping those with a battery level.
    static func parseSystemProfiler(_ data: Data) -> [Device] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sections = root["SPBluetoothDataType"] as? [[String: Any]] else { return [] }
        var out: [Device] = []
        for section in sections {
            for entry in section["device_connected"] as? [[String: Any]] ?? [] {
                for (name, value) in entry {
                    guard let info = value as? [String: Any] else { continue }
                    func pct(_ key: String) -> Int? {
                        (info[key] as? String).flatMap { Int($0.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)) }
                    }
                    var levels: [(String, Int)] = []
                    if let v = pct("device_batteryLevelLeft") { levels.append(("L", v)) }
                    if let v = pct("device_batteryLevelRight") { levels.append(("R", v)) }
                    if let v = pct("device_batteryLevelCase") { levels.append(("Case", v)) }
                    if let v = pct("device_batteryLevelMain") ?? pct("device_batteryLevel") { levels.append(("", v)) }
                    guard !levels.isEmpty else { continue }
                    out.append(Device(name: name, address: (info["device_address"] as? String)?.uppercased(),
                                      kind: info["device_minorType"] as? String ?? "", levels: levels))
                }
            }
        }
        return out
    }

    /// One row per device: Bluetooth info wins for multi-part devices, HID adds accessories and charging state.
    static func merge(bt: [Device], hid: [Device]) -> [Device] {
        var result = bt
        for h in hid {
            if let i = result.firstIndex(where: { ($0.address != nil && $0.address == h.address) || $0.name == h.name }) {
                result[i].charging = result[i].charging || h.charging
            } else {
                result.append(h)
            }
        }
        return result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
