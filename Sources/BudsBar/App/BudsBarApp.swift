import ServiceManagement
import SwiftUI
import UserNotifications

@main
struct BudsBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        if Bundle.main.bundleIdentifier != nil {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        DispatchQueue.main.async { PreviewWindow.showIfRequested(); Probe.runIfRequested(); ChannelProbe.runIfRequested() }
    }

    var body: some Scene {
        // The menu bar item and its panel are AppKit (see StatusBarController); SwiftUI needs at least one scene.
        Settings { EmptyView() }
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
