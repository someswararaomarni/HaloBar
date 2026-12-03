import Carbon.HIToolbox
import Foundation

/// System-wide keyboard shortcuts through Carbon hot keys (no Accessibility permission needed).
enum HotKeys {
    struct Shortcut: Identifiable {
        let id: UInt32
        let title: String
        let keyCode: Int
        let key: String
        let action: () -> Void
        var display: String { "⌃⌥⌘\(key)" }
    }

    static let modifiers = UInt32(controlKey | optionKey | cmdKey)
    static let all: [Shortcut] = [
        Shortcut(id: 1, title: "Cycle noise control", keyCode: kVK_ANSI_N, key: "N") { Commands.cycleNoise() },
        Shortcut(id: 2, title: "Open HaloBar", keyCode: kVK_ANSI_H, key: "H") { StatusBarController.shared?.open() },
        Shortcut(id: 3, title: "Connect / disconnect", keyCode: kVK_ANSI_C, key: "C") { Commands.toggleConnection() },
        Shortcut(id: 4, title: "Noise Cancelling", keyCode: kVK_ANSI_A, key: "A") { Commands.setNoise(.anc) },
        Shortcut(id: 5, title: "Transparency", keyCode: kVK_ANSI_T, key: "T") { Commands.setNoise(.ambient) },
        Shortcut(id: 6, title: "Send to phone", keyCode: kVK_ANSI_P, key: "P") { Commands.sendToPhone() },
    ]

    private static var refs: [EventHotKeyRef] = []
    private static var handler: EventHandlerRef?

    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "globalShortcuts") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "globalShortcuts"); apply() }
    }

    static func apply() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        guard enabled else { return }
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var hk = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                  nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
                DispatchQueue.main.async { HotKeys.all.first { $0.id == hk.id }?.action() }
                return noErr
            }, 1, &spec, nil, &handler)
        }
        for s in all {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: OSType(0x48414C4F), id: s.id)   // 'HALO'
            if RegisterEventHotKey(UInt32(s.keyCode), modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
                refs.append(ref)
            } else {
                LogFile.append("Shortcut \(s.display) is taken by another app")
            }
        }
    }
}
