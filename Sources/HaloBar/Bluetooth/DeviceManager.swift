import AppKit
import Foundation
import IOBluetooth
import Observation
import UserNotifications

struct PairedBuds: Identifiable, Equatable {
    let id: String          // Bluetooth address
    let name: String
    let family: BudsFamily
    let isConnected: Bool
    let device: IOBluetoothDevice

    static func == (a: PairedBuds, b: PairedBuds) -> Bool {
        a.id == b.id && a.name == b.name && a.isConnected == b.isConnected
    }
}

/// Watches paired buds, opens a control session to whichever one is connected,
/// and lets the user connect/switch between them.
@Observable
final class DeviceManager: NSObject {
    static let shared = DeviceManager()

    var devices: [PairedBuds] = []
    var session: BudsSession?
    var connectingID: String?
    /// True while the menu bar panel is on screen; the 3D view only animates then.
    var panelVisible = false

    @ObservationIgnored private var connectNote: IOBluetoothUserNotification?
    @ObservationIgnored private var disconnectNotes: [String: IOBluetoothUserNotification] = [:]
    @ObservationIgnored private var batteryTimer: Timer?
    @ObservationIgnored private var lowBatteryAlerted = false
    @ObservationIgnored private var wasCharging = false
    @ObservationIgnored private var chargedAlerted = false
    @ObservationIgnored private var autoSwitcher: AutoSwitcher?

    /// The buds "Auto switch to Mac" acts on: the last ones used here, else the first paired.
    var autoSwitchTarget: PairedBuds? {
        let last = UserDefaults.standard.string(forKey: "lastDevice")
        return devices.first { $0.id == last } ?? devices.first
    }

    override init() {
        super.init()
        LinkedDevice.thisMacAddress = (IOBluetoothHostController.default()?.addressAsString() ?? "")
            .replacingOccurrences(of: "-", with: ":")
        refresh()
        connectNote = IOBluetoothDevice.register(forConnectNotifications: self,
                                                 selector: #selector(deviceConnected(_:device:)))
        let previewing = CommandLine.arguments.contains("--preview")
        if !previewing {
            ensureSession()
            // Right after launch (or login) the Bluetooth stack may not report connections yet, and
            // connect notifications don't fire for buds that were already connected, so look again.
            for delay in [1.5, 4.0, 10.0] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.ensureSession() }
            }
            BluetoothLink.onAudioDevicesChanged { [weak self] in
                // Let macOS finish adding or swapping the audio devices first.
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self?.syncWithAudio() }
            }
            autoSwitcher = AutoSwitcher(manager: self)
            MicRouter.shared.start()
            VolumeGuard.shared.start()
            PairAssistant.shared.start()
        }
        batteryTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.checkLowBattery()
            if let s = self?.session, s.status == .connected { self?.checkSmartAlerts(s) }
            if !previewing { self?.ensureSession() }
        }
    }

    /// Follows buds that came or went without a Bluetooth notification (see `BluetoothLink`).
    private func syncWithAudio() {
        if let s = session, !BluetoothLink.isConnected(s.device) {
            LogFile.append("\(s.driver.modelName) left (audio device gone)")
            s.close()
            session = nil
        }
        if let id = connectingID, devices.first(where: { $0.id == id }).map({ BluetoothLink.isConnected($0.device) }) == true {
            connectingID = nil
        }
        refresh()
        ensureSession()
    }

    /// Starts a control session if supported buds are connected but none is running.
    func ensureSession() {
        if let session, session.status != .closed { return }
        refresh()
        guard let connected = devices.first(where: \.isConnected) else { return }
        watchDisconnect(connected.device)
        startSession(connected.device)
    }

    static func driver(for device: IOBluetoothDevice) -> BudsDriver? { driver(forName: device.name ?? "") }

    static func driver(forName name: String) -> BudsDriver? {
        if OppoDriver.matches(name) { return OppoDriver(name: name) }
        if let m = SonyDriver.Model.detect(name) { return SonyDriver(model: m) }
        if SoundcoreDriver.matches(name) { return SoundcoreDriver(name: name) }
        if let m = NothingDriver.Model.detect(name) { return NothingDriver(model: m) }
        if HuaweiDriver.matches(name) { return HuaweiDriver(name: name) }
        if PixelDriver.matches(name) { return PixelDriver(name: name) }
        if RedmiDriver.matches(name) { return RedmiDriver(name: name) }
        if JBLDriver.matches(name) { return JBLDriver(name: name) }
        if NoiseDriver.matches(name) { return NoiseDriver(name: name) }
        if let model = SamsungDriver.Model.detect(name) { return SamsungDriver(model: model) }
        return nil
    }

    func refresh() {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        var byAddress: [String: PairedBuds] = [:]
        for d in paired {
            guard let driver = Self.driver(for: d), let address = d.addressString else { continue }
            let entry = PairedBuds(id: address, name: d.name ?? driver.modelName, family: driver.family,
                                   isConnected: BluetoothLink.isConnected(d), device: d)
            if let existing = byAddress[address], existing.isConnected && !entry.isConnected { continue }
            byAddress[address] = entry
        }
        devices = byAddress.values
            .sorted { ($0.isConnected ? 0 : 1, $0.name) < ($1.isConnected ? 0 : 1, $1.name) }
    }

    // MARK: Sessions

    func startSession(_ device: IOBluetoothDevice) {
        guard let driver = Self.driver(for: device) else { return }
        if let session, session.address == device.addressString, session.status != .closed,
           !isFailed(session.status) { return }
        session?.close()
        let s = BudsSession(device: device, driver: driver)
        session = s
        if let address = device.addressString { UserDefaults.standard.set(address, forKey: "lastDevice") }
        s.open()
    }

    func retry() {
        guard let device = session?.device else { return }
        session?.close()
        session = nil
        startSession(device)
    }

    private func isFailed(_ s: BudsSession.Status) -> Bool {
        if case .failed = s { return true }
        return false
    }

    /// Connects the buds to this Mac (baseband + audio). The session starts from the connect notification.
    func connect(_ buds: PairedBuds, byUser: Bool = true) {
        if byUser { autoSwitcher?.userConnected(buds.id) }
        connectingID = buds.id
        if buds.isConnected {
            startSession(buds.device)
            connectingID = nil
            return
        }
        let result = buds.device.openConnection(self)
        if result != kIOReturnSuccess { connectingID = nil }
    }

    /// Lets the buds go for the phone, and keeps Auto Switch off them until they're connected here again.
    func sendToPhone(_ buds: PairedBuds) {
        disconnect(buds)
        autoSwitcher?.sentToPhone(buds.id)
    }

    func disconnect(_ buds: PairedBuds, byUser: Bool = true) {
        if byUser { autoSwitcher?.userDisconnected() }
        if session?.address == buds.id {
            session?.close()
            session = nil
        }
        buds.device.closeConnection()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.refresh() }
    }

    @objc func connectionComplete(_ device: IOBluetoothDevice!, status: IOReturn) {
        if status != kIOReturnSuccess { connectingID = nil }
        refresh()
    }

    @objc private func deviceConnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        guard Self.driver(for: device) != nil, !CommandLine.arguments.contains("--preview") else { return }
        PairAssistant.shared.budsConnected(device)
        watchDisconnect(device)
        refresh()
        // Give macOS a moment to bring up the audio profiles before opening the control channel.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self, BluetoothLink.isConnected(device) else { return }
            self.connectingID = nil
            if self.session == nil || self.session?.status != .connected || self.session?.address == device.addressString {
                self.startSession(device)
            }
        }
    }

    private func watchDisconnect(_ device: IOBluetoothDevice) {
        guard let address = device.addressString, disconnectNotes[address] == nil else { return }
        disconnectNotes[address] = device.register(forDisconnectNotification: self,
                                                   selector: #selector(deviceDisconnected(_:device:)))
    }

    @objc private func deviceDisconnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        note.unregister()
        if let address = device.addressString { disconnectNotes[address] = nil }
        if Self.driver(for: device) != nil { SoundThemes.play(.disconnect) }
        if session?.address == device.addressString {
            session?.close()
            session = nil
        }
        refresh()
        if session == nil, let other = devices.first(where: \.isConnected) {
            startSession(other.device)
        }
    }

    // MARK: Low battery

    private func checkLowBattery() {
        guard UserDefaults.standard.object(forKey: "lowBatteryAlerts") as? Bool ?? true,
              let session, session.status == .connected,
              let level = session.driver.state.lowestBudBattery else { return }
        let anyCharging = session.driver.state.chargingLeft || session.driver.state.chargingRight
        if level <= 15, !lowBatteryAlerted, !anyCharging {
            lowBatteryAlerted = true
            SoundThemes.play(.low)
            let content = UNMutableNotificationContent()
            content.title = "\(session.driver.modelName) battery low"
            content.body = "An earbud is at \(level)%. Time to put them back in the case."
            UNUserNotificationCenter.current().add(
                UNNotificationRequest(identifier: "lowbattery", content: content, trigger: nil))
        } else if level >= 30 {
            lowBatteryAlerted = false
        }
    }

    /// "Fully charged" once the buds reach 100 % while charging, and an evening nudge when the case is low.
    private func checkSmartAlerts(_ session: BudsSession) {
        guard UserDefaults.standard.object(forKey: "smartBatteryAlerts") as? Bool ?? true else { return }
        let s = session.driver.state
        let charging = s.chargingLeft || s.chargingRight
        let levels = [s.batteryLeft, s.batteryRight].compactMap { $0 }
        if charging, !levels.isEmpty, levels.allSatisfy({ $0 >= 100 }), wasCharging, !chargedAlerted {
            chargedAlerted = true
            SoundThemes.play(.charged)
            notify("charged", "\(session.driver.modelName) fully charged", "Both earbuds are at 100%.")
        }
        if !charging { chargedAlerted = false }
        wasCharging = charging

        let hour = Calendar.current.component(.hour, from: .now)
        let today = Date.now.formatted(.iso8601.year().month().day())
        if let c = s.batteryCase, c <= 25, !s.chargingCase, hour >= 19,
           UserDefaults.standard.string(forKey: "caseReminderDay") != today {
            UserDefaults.standard.set(today, forKey: "caseReminderDay")
            notify("case", "Charge your case tonight", "The \(session.driver.modelName) case is at \(c)%, so charge it before tomorrow.")
        }
    }

    private func notify(_ id: String, _ title: String, _ body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }
}
