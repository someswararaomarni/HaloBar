import AppKit
import ServiceManagement
import SwiftUI
import UserNotifications

/// Pure AppKit entry point. HaloBar lives only in the menu bar, so there are no SwiftUI scenes:
/// a SwiftUI `App` must declare a window, and macOS showed that empty window when the app was opened.
@main
enum HaloBarMain {
    static let delegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)   // no Dock icon, no app menu
        // A menu bar app has no windows most of the time; without this, macOS's Automatic Termination
        // quietly quits HaloBar after its last window (tour, About, Troubleshoot) closes.
        ProcessInfo.processInfo.automaticTerminationSupportEnabled = false
        ProcessInfo.processInfo.disableAutomaticTermination("HaloBar lives in the menu bar")
        ProcessInfo.processInfo.disableSuddenTermination()
        app.delegate = delegate
        SettingsMigration.importFromBudsBar()
        if Bundle.main.bundleIdentifier != nil {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        DispatchQueue.main.async { PreviewWindow.showIfRequested(); Probe.runIfRequested(); ChannelProbe.runIfRequested(); RaceProbe.runIfRequested(); ToyFrames.runIfRequested() }
        app.run()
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

/// HaloBar used to be called BudsBar (bundle id app.budsbar.BudsBar). On first launch, copy its settings
/// (theme, buds colours, auto switch, remembered RFCOMM channels…) so nothing has to be set up again.
enum SettingsMigration {
    static func importFromBudsBar() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: "importedBudsBarSettings"),
              let old = UserDefaults(suiteName: "app.budsbar.BudsBar")?.persistentDomain(forName: "app.budsbar.BudsBar") else { return }
        for (key, value) in old where d.object(forKey: key) == nil { d.set(value, forKey: key) }
        d.set(true, forKey: "importedBudsBarSettings")
    }
}
