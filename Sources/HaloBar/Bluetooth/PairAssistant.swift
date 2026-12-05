import AppKit
import CoreBluetooth
import IOBluetooth
import SwiftUI

/// Spots supported buds that are in pairing mode and offers to pair them with a small pop-up.
///
/// Buds in pairing mode send a Google Fast Pair Bluetooth LE signal (service 0xFE2C with a
/// 3-byte model ID). That signal doesn't carry the buds' classic Bluetooth address, so when it's
/// seen HaloBar runs a short classic search to find the unpaired buds by name, then pairs them.
final class PairAssistant: NSObject, CBCentralManagerDelegate, IOBluetoothDeviceInquiryDelegate, ObservableObject {
    static let shared = PairAssistant()
    static var enabled: Bool { UserDefaults.standard.object(forKey: "pairToast") as? Bool ?? true }

    enum Phase: Equatable { case looking, ready, pairing, paired, failed, notFound }

    @Published var phase: Phase = .looking
    @Published var name: String?

    private var central: CBCentralManager?
    private var inquiry: IOBluetoothDeviceInquiry?
    private var pairer: IOBluetoothDevicePair?
    private var candidate: IOBluetoothDevice?
    private var lastSignal: Date?
    private var dismissedUntilGone = false
    private var active = false
    private var timer: Timer?
    private let fastPair = CBUUID(string: "FE2C")

    func start() {
        guard central == nil else { return }
        central = CBCentralManager(delegate: self, queue: .main)
        // The signal stops when the case closes or the buds pair; notice that and tidy up.
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.checkGone() }
    }

    /// From the menu: search for buds in pairing mode even without a Fast Pair signal.
    func pairNew() {
        dismissedUntilGone = false
        begin(manual: true)
    }

    // MARK: Fast Pair signal

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        guard c.state == .poweredOn else { return }
        c.scanForPeripherals(withServices: [fastPair], options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData ad: [String: Any], rssi: NSNumber) {
        guard let data = (ad[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data])?[fastPair],
              data.count == 3 else { return }   // 3 bytes = discoverable (pairing mode); longer = already paired somewhere
        // Only when it's close by, so a neighbour's buds don't pop up.
        guard rssi.intValue > -75, rssi.intValue != 127 else { return }
        lastSignal = Date()
        guard Self.enabled, !dismissedUntilGone, !active else { return }
        LogFile.append("Pair: Fast Pair model \(data.map { String(format: "%02X", $0) }.joined()) in pairing mode, RSSI \(rssi)")
        begin(manual: false)
    }

    private func checkGone() {
        guard let last = lastSignal, Date().timeIntervalSince(last) > 25 else { return }
        lastSignal = nil
        dismissedUntilGone = false
        if active, [.looking, .ready, .notFound].contains(phase) { finish(after: 0) }
    }

    // MARK: Finding the buds

    private func begin(manual: Bool) {
        active = true
        candidate = nil
        name = nil
        phase = .looking
        PairToast.show()
        search()
    }

    private func search() {
        inquiry?.stop()
        let q = IOBluetoothDeviceInquiry(delegate: self)
        q?.inquiryLength = 8
        q?.updateNewDeviceNames = true
        q?.setSearchCriteria(BluetoothServiceClassMajor(kBluetoothServiceClassMajorAny),
                             majorDeviceClass: BluetoothDeviceClassMajor(kBluetoothDeviceClassMajorAudio),
                             minorDeviceClass: BluetoothDeviceClassMinor(kBluetoothDeviceClassMinorAny))
        inquiry = q
        if q?.start() != kIOReturnSuccess { phase = .notFound }
    }

    private func consider(_ device: IOBluetoothDevice) {
        guard candidate == nil, !device.isPaired(), let n = device.name, !n.isEmpty,
              let driver = DeviceManager.driver(forName: n) else { return }
        candidate = device
        name = n
        _ = driver
        LogFile.append("Pair: found \(n) (\(device.addressString ?? "?"))")
        withAnimation(.snappy) { phase = .ready }
        inquiry?.stop()
    }

    func deviceInquiryDeviceFound(_ sender: IOBluetoothDeviceInquiry!, device: IOBluetoothDevice!) {
        if let device { consider(device) }
    }

    func deviceInquiryDeviceNameUpdated(_ sender: IOBluetoothDeviceInquiry!, device: IOBluetoothDevice!, devicesRemaining: UInt32) {
        if let device { consider(device) }
    }

    func deviceInquiryComplete(_ sender: IOBluetoothDeviceInquiry!, error: IOReturn, aborted: Bool) {
        guard sender === inquiry, candidate == nil, active, phase == .looking else { return }
        withAnimation(.snappy) { phase = .notFound }
    }

    // MARK: Pairing

    func pair() {
        guard let device = candidate else { retry(); return }
        withAnimation(.snappy) { phase = .pairing }
        let p = IOBluetoothDevicePair(device: device)
        p?.delegate = self
        pairer = p
        if p?.start() != kIOReturnSuccess { withAnimation(.snappy) { phase = .failed } }
    }

    @objc func devicePairingFinished(_ sender: Any!, error: IOReturn) {
        guard let device = candidate else { return }
        if error == kIOReturnSuccess {
            LogFile.append("Pair: paired \(device.name ?? "")")
            withAnimation(.snappy) { phase = .paired }
            device.openConnection()
            DeviceManager.shared.refresh()
            finish(after: 2)
        } else {
            LogFile.append("Pair: failed, error \(error)")
            withAnimation(.snappy) { phase = .failed }
        }
    }

    func retry() {
        candidate = nil
        withAnimation(.snappy) { phase = .looking }
        search()
    }

    /// The ✕ button: hide it, and don't offer these buds again until they leave pairing mode.
    func dismiss() {
        dismissedUntilGone = lastSignal != nil
        finish(after: 0)
    }

    private func finish(after seconds: Double) {
        inquiry?.stop()
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [self] in
            PairToast.hide()
            active = false
            candidate = nil
        }
    }
}

// MARK: - Pop-up

enum PairToast {
    private static var panel: NSPanel?
    private static let model = PairToastModel()
    static let size = NSSize(width: 440, height: 96)

    static func show() {
        let p = panel ?? makePanel()
        panel = p
        if let screen = NSScreen.main {
            let f = screen.frame, v = screen.visibleFrame
            p.setFrameOrigin(NSPoint(x: f.midX - size.width / 2, y: v.maxY - size.height - 8))
        }
        p.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) { model.shown = true }
        }
    }

    static func hide() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { model.shown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { if !model.shown { panel?.orderOut(nil) } }
    }

    /// Diagnostics: shows the pop-up in a given phase and saves it as a PNG.
    static func snapshot(phase: PairAssistant.Phase, to path: String) {
        let a = PairAssistant.shared
        a.name = "realme Buds Air8"
        a.phase = phase
        show()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if let v = panel?.contentView { PreviewWindow.snapshot(v, to: path) }
            NSApp.terminate(nil)
        }
    }

    private static func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let host = NSHostingView(rootView: PairToastView(model: model, assistant: .shared))
        host.frame = NSRect(origin: .zero, size: size)
        p.contentView = host
        return p
    }
}

final class PairToastModel: ObservableObject {
    @Published var shown = false
}

struct PairToastView: View {
    @ObservedObject var model: PairToastModel
    @ObservedObject var assistant: PairAssistant

    private var subtitle: String {
        switch assistant.phase {
        case .looking: return "Ready to pair · finding them…"
        case .ready: return "Ready to pair with this Mac"
        case .pairing: return "Pairing…"
        case .paired: return "Paired. Connecting…"
        case .failed: return "Couldn't pair. Keep the case open and try again."
        case .notFound: return "Couldn't find them. Keep the case open near your Mac."
        }
    }

    var body: some View {
        let s = model.shown
        let phase = assistant.phase
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(Color.accentColor.opacity(0.2))
                Image(systemName: phase == .paired ? "checkmark" : "earbuds")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(phase == .paired ? .green : .white)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.pulse, options: .repeating, isActive: s && phase == .looking)
            }
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(assistant.name ?? "Earbuds nearby").font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white).lineLimit(1)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(.white.opacity(0.65))
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
            }
            Spacer(minLength: 4)
            switch phase {
            case .looking, .pairing:
                ProgressView().controlSize(.small).tint(.white)
            case .ready:
                pill("Pair", prominent: true) { assistant.pair() }
            case .failed, .notFound:
                pill("Try Again", prominent: false) { assistant.retry() }
            case .paired:
                EmptyView()
            }
            Button { assistant.dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.white.opacity(0.12)))
            }
            .buttonStyle(.plain)
            .help("Dismiss")
        }
        .padding(.horizontal, 14)
        .frame(width: 430, height: 76)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.black)
            .shadow(color: .black.opacity(0.35), radius: 16, y: 8))
        .scaleEffect(s ? 1 : 0.6, anchor: .top)
        .opacity(s ? 1 : 0)
        .offset(y: s ? 0 : -24)
        .frame(width: PairToast.size.width, height: PairToast.size.height, alignment: .top)
        .environment(\.colorScheme, .dark)
    }

    private func pill(_ title: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Capsule().fill(prominent ? Color.accentColor : Color.white.opacity(0.14)))
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }
}
