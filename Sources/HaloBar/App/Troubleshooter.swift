import AppKit
import IOBluetooth
import SwiftUI

/// "Buds not working?" Checks each link in the chain from the Mac's Bluetooth to the buds' control
/// channel, stops at the first problem and offers the fix for it.
final class Troubleshooter: ObservableObject {
    enum Status { case waiting, checking, ok, failed, warning }

    struct Step: Identifiable {
        let id: Int
        let title: String
        var status: Status = .waiting
        var detail = ""
        var fix: Fix?
    }

    enum Fix {
        case openBluetooth, connect, resetChannel, repair, openPrivacy
        var title: String {
            switch self {
            case .openBluetooth: "Open Bluetooth Settings"
            case .connect: "Connect"
            case .resetChannel: "Reset and Reconnect"
            case .repair: "How to Re-pair"
            case .openPrivacy: "Open Privacy Settings"
            }
        }
    }

    @Published var steps: [Step] = []
    @Published var running = false
    @Published var showRepair = false
    @Published var done = false

    static let titles = ["Bluetooth is on", "HaloBar can use Bluetooth", "Supported buds are paired",
                         "Buds are connected to this Mac", "Control channel answers", "Buds report their status"]

    var manager: DeviceManager { .shared }
    var buds: PairedBuds? { manager.devices.first(where: \.isConnected) ?? manager.autoSwitchTarget }

    func run() {
        steps = Self.titles.enumerated().map { Step(id: $0.offset, title: $0.element) }
        running = true
        done = false
        showRepair = false
        check(0)
    }

    private func check(_ i: Int) {
        guard i < steps.count else { finish(); return }
        withAnimation(.snappy) { steps[i].status = .checking }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [self] in
            let (status, detail, fix) = evaluate(i)
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                steps[i].status = status
                steps[i].detail = detail
                steps[i].fix = fix
            }
            if status == .failed { finish() } else { check(i + 1) }
        }
    }

    private func finish() {
        running = false
        done = true
        LogFile.append("Troubleshooter: " + steps.map { "\($0.title)=\($0.status)" }.joined(separator: ", "))
    }

    private func evaluate(_ i: Int) -> (Status, String, Fix?) {
        switch i {
        case 0:
            let on = IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateON
            return on ? (.ok, "", nil) : (.failed, "Turn Bluetooth on in Control Centre or System Settings.", .openBluetooth)
        case 1:
            // Without permission macOS reports no paired devices at all.
            let any = !(IOBluetoothDevice.pairedDevices() ?? []).isEmpty
            return any ? (.ok, "", nil)
                : (.failed, "Allow HaloBar in System Settings → Privacy & Security → Bluetooth.", .openPrivacy)
        case 2:
            guard !manager.devices.isEmpty else {
                return (.failed, "No buds HaloBar supports are paired with this Mac. Put them in pairing mode and pair them in Bluetooth Settings.", .repair)
            }
            return (.ok, manager.devices.map(\.name).joined(separator: ", "), nil)
        case 3:
            if let b = manager.devices.first(where: \.isConnected) { return (.ok, b.name, nil) }
            return (.failed, "Take the buds out of the case near your Mac, then connect. If they're connected to your phone, disconnect them there first (or turn on dual-device connection).", .connect)
        case 4:
            switch manager.session?.status {
            case .connected?: return (.ok, "", nil)
            case .connecting?: return (.warning, "Still connecting. If this lasts more than a minute, reset the saved channel.", .resetChannel)
            case .failed(let m)?: return (.failed, m + " Resetting makes HaloBar look for the channel again.", .resetChannel)
            default: return (.failed, "HaloBar hasn't opened the control channel yet.", .resetChannel)
            }
        default:
            let s = manager.session?.driver.state
            if s?.batteryLeft != nil || s?.batteryRight != nil { return (.ok, "Battery and settings are coming through.", nil) }
            if manager.session?.driver.family == .noise {
                return (.warning, "Noise buds have early support: connection works, but settings aren't available yet.", nil)
            }
            return (.warning, "Connected, but no battery reading yet. Wait a few seconds or reset the channel.", .resetChannel)
        }
    }

    func apply(_ fix: Fix) {
        switch fix {
        case .openBluetooth: openBluetoothSettings()
        case .openPrivacy:
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth")!)
        case .connect:
            if let b = buds { manager.connect(b) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { self.run() }
        case .resetChannel:
            // Forget the remembered RFCOMM channel and open the session again from scratch.
            if let address = manager.session?.address ?? buds?.id {
                UserDefaults.standard.removeObject(forKey: "rfcomm.\(address)")
            }
            LogFile.append("Troubleshooter: reset saved channel")
            if manager.session != nil { manager.retry() } else { manager.ensureSession() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { self.run() }
        case .repair:
            withAnimation(.snappy) { showRepair = true }
        }
    }

    /// How to put this brand's buds back into pairing mode.
    var repairSteps: [String] {
        let family = manager.session?.driver.family ?? manager.devices.first?.family
        var s = ["Open Bluetooth Settings on this Mac, find the buds, click ⓘ and choose Forget This Device."]
        switch family {
        case .samsung?: s.append("Put both buds in the case, keep the lid open, then touch and hold both touchpads for about 3 seconds until the case light blinks.")
        case .oppo?: s.append("With both buds in the case and the lid open, hold the case button for 3 seconds until the light blinks white.")
        case .sony?: s.append("Put the buds in your ears and touch and hold both sensors for about 5 seconds (headphones: hold the power button for 7 seconds).")
        case .jbl?: s.append("Turn the headphones on and press the Bluetooth button until the light flashes.")
        case .xiaomi?: s.append("With the buds in the case and the lid open, hold the case button for 2–3 seconds until the light blinks white.")
        case .nothing?: s.append("With the buds in the case and the lid open, hold the case button for 2 seconds.")
        case .soundcore?, .huawei?, .pixel?, .noise?, nil: s.append("Put the buds in pairing mode as the manual describes (usually: buds in the case, lid open, hold the case button until the light blinks).")
        }
        s.append("Pair them again in Bluetooth Settings. HaloBar picks them up on its own.")
        return s
    }

    // MARK: Window

    private static var window: NSWindow?

    static func show() {
        let model = Troubleshooter()
        let w = window ?? NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 500),
                                   styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = "Troubleshoot HaloBar"
        w.titlebarAppearsTransparent = true
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: TroubleshooterView(model: model))
        w.center()
        window = w
        NSApp.activate()
        w.makeKeyAndOrderFront(nil)
        model.run()
    }
}

struct TroubleshooterView: View {
    @ObservedObject var model: Troubleshooter

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "stethoscope").font(.system(size: 24)).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Buds not working?").font(.system(size: 17, weight: .bold))
                    Text("HaloBar checks each step and stops at the first problem.")
                        .font(.system(size: 11.5)).foregroundStyle(.secondary)
                }
            }
            .padding(.top, 18)

            VStack(alignment: .leading, spacing: 10) {
                ForEach(model.steps) { step in StepRow(step: step) { model.apply($0) } }
            }

            if model.showRepair {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Re-pair your buds").font(.system(size: 12.5, weight: .semibold))
                    ForEach(Array(model.repairSteps.enumerated()), id: \.offset) { i, s in
                        HStack(alignment: .top, spacing: 6) {
                            Text("\(i + 1).").font(.system(size: 11.5, weight: .semibold)).frame(width: 16, alignment: .leading)
                            Text(s).font(.system(size: 11.5)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Button("Open Bluetooth Settings") { openBluetoothSettings() }.controlSize(.small)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            Spacer(minLength: 0)
            if model.done {
                let allGood = model.steps.allSatisfy { $0.status == .ok }
                HStack {
                    Label(allGood ? "Everything looks good." : "Fix the step above, then check again.",
                          systemImage: allGood ? "checkmark.seal.fill" : "info.circle")
                        .font(.system(size: 12)).foregroundStyle(allGood ? .green : .secondary)
                    Spacer()
                    Button("Show Log") { NSWorkspace.shared.activateFileViewerSelecting([LogFile.url]) }.controlSize(.small)
                    Button("Check Again") { model.run() }.controlSize(.small).keyboardShortcut(.defaultAction)
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 22).padding(.bottom, 18)
        .frame(width: 440, height: 500, alignment: .top)
    }
}

struct StepRow: View {
    let step: Troubleshooter.Step
    let onFix: (Troubleshooter.Fix) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Group {
                switch step.status {
                case .waiting: Image(systemName: "circle").foregroundStyle(.tertiary)
                case .checking: ProgressView().controlSize(.small)
                case .ok: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                case .failed: Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                case .warning: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            }
            .font(.system(size: 16))
            .frame(width: 20, height: 20)
            .transition(.scale.combined(with: .opacity))

            VStack(alignment: .leading, spacing: 3) {
                Text(step.title).font(.system(size: 13, weight: step.status == .waiting ? .regular : .medium))
                    .foregroundStyle(step.status == .waiting ? .secondary : .primary)
                if !step.detail.isEmpty {
                    Text(step.detail).font(.system(size: 11)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let fix = step.fix, step.status != .ok {
                    Button(fix.title) { onFix(fix) }.controlSize(.small).padding(.top, 2)
                }
            }
        }
    }
}
