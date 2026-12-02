import ServiceManagement
import SwiftUI
import UserNotifications

@main
struct BudsBarApp: App {
    private let manager = DeviceManager.shared
    @AppStorage("showPercent") private var showPercent = true

    init() {
        if Bundle.main.bundleIdentifier != nil {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        DispatchQueue.main.async { PreviewWindow.showIfRequested(); Probe.runIfRequested(); ChannelProbe.runIfRequested() }
    }

    var body: some Scene {
        MenuBarExtra {
            PopoverView(manager: manager)
        } label: {
            MenuBarLabel(manager: manager, showPercent: showPercent)
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuBarLabel: View {
    let manager: DeviceManager
    let showPercent: Bool

    var body: some View {
        let connected = manager.session?.status == .connected
        HStack(spacing: 3) {
            Image(systemName: connected ? "earbuds" : "earbuds.case")
            if showPercent, connected, let level = manager.session?.driver.state.lowestBudBattery {
                Text("\(level)%").monospacedDigit()
            }
        }
    }
}

final class LaunchAtLoginModel: ObservableObject {
    @Published var isOn = LaunchAtLogin.isEnabled
    func set(_ on: Bool) {
        LaunchAtLogin.set(on)
        isOn = LaunchAtLogin.isEnabled
    }
}

enum LaunchAtLogin {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            logger.error("Launch at login: \(error.localizedDescription, privacy: .public)")
        }
    }
}
