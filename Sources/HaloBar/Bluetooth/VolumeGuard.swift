import AppKit
import CoreAudio
import SwiftUI

/// Warns with a small pop-up when the volume on the buds goes above a set level.
/// It warns once each time the volume crosses the level, and again only after it has dropped back below.
final class VolumeGuard {
    static let shared = VolumeGuard()
    static let defaultLimit = 60

    static var enabled: Bool { UserDefaults.standard.object(forKey: "volumeWarning") as? Bool ?? true }
    static var limit: Int {
        let v = UserDefaults.standard.integer(forKey: "volumeWarningLimit")
        return v == 0 ? defaultLimit : v
    }

    private var device: AudioDeviceID = 0
    private var armed = true
    private var started = false
    private lazy var volumeListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.check() }

    func start() {
        guard !started else { return }
        started = true
        var addr = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main) { [weak self] _, _ in
            self?.attach()
        }
        attach()
    }

    /// Follows the current output device and listens to its volume.
    private func attach() {
        if device != 0 {
            for el in [kAudioObjectPropertyElementMain, 1, 2] {
                var a = Self.address(kAudioDevicePropertyVolumeScalar, scope: kAudioDevicePropertyScopeOutput, element: el)
                AudioObjectRemovePropertyListenerBlock(device, &a, .main, volumeListener)
            }
        }
        device = Self.defaultOutput() ?? 0
        guard device != 0 else { return }
        for el in [kAudioObjectPropertyElementMain, 1, 2] {
            var a = Self.address(kAudioDevicePropertyVolumeScalar, scope: kAudioDevicePropertyScopeOutput, element: el)
            if AudioObjectHasProperty(device, &a) {
                AudioObjectAddPropertyListenerBlock(device, &a, .main, volumeListener)
            }
        }
        // Don't warn the moment buds connect at a volume that was already set; only when it's raised.
        armed = (Self.volume(device) ?? 0) < Double(Self.limit) / 100
    }

    private func check() {
        guard Self.enabled, Self.transport(device) == kAudioDeviceTransportTypeBluetooth,
              let v = Self.volume(device) else { return }
        let limit = Double(Self.limit) / 100
        if v > limit + 0.005, armed {
            armed = false
            VolumeToast.show(percent: Int((v * 100).rounded()), limit: Self.limit)
        } else if v < limit - 0.03 {
            armed = true
            VolumeToast.hideIfShown()
        } else if !armed {
            VolumeToast.update(percent: Int((v * 100).rounded()))
        }
    }

    /// Sets the buds' volume to the limit (from the pop-up's button).
    func lowerToLimit() {
        guard device != 0 else { return }
        var value = Float32(Double(Self.limit) / 100)
        for el in [kAudioObjectPropertyElementMain, 1, 2] {
            var a = Self.address(kAudioDevicePropertyVolumeScalar, scope: kAudioDevicePropertyScopeOutput, element: el)
            if AudioObjectHasProperty(device, &a) {
                AudioObjectSetPropertyData(device, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
            }
        }
        armed = true
    }

    // MARK: CoreAudio

    private static func address(_ s: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                                element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: element)
    }

    private static func defaultOutput() -> AudioDeviceID? {
        var addr = address(kAudioHardwarePropertyDefaultOutputDevice)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id) == noErr, id != 0 else { return nil }
        return id
    }

    private static func transport(_ id: AudioDeviceID) -> UInt32 {
        var addr = address(kAudioDevicePropertyTransportType)
        var t = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &t)
        return t
    }

    /// The loudest channel's volume, 0...1.
    private static func volume(_ id: AudioDeviceID) -> Double? {
        var best: Float32?
        for el in [kAudioObjectPropertyElementMain, 1, 2] {
            var a = address(kAudioDevicePropertyVolumeScalar, scope: kAudioDevicePropertyScopeOutput, element: el)
            guard AudioObjectHasProperty(id, &a) else { continue }
            var v = Float32(0)
            var size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectGetPropertyData(id, &a, 0, nil, &size, &v) == noErr { best = max(best ?? 0, v) }
        }
        return best.map(Double.init)
    }
}

// MARK: - Pop-up

enum VolumeToast {
    private static var panel: NSPanel?
    private static var hideWork: DispatchWorkItem?
    private static let model = VolumeToastModel()
    static let size = NSSize(width: 420, height: 92)

    static func show(percent: Int, limit: Int) {
        let p = panel ?? makePanel()
        panel = p
        model.percent = percent
        model.limit = limit
        if let screen = NSScreen.main {
            let f = screen.frame, v = screen.visibleFrame
            p.setFrameOrigin(NSPoint(x: f.midX - size.width / 2, y: v.maxY - size.height - 8))
        }
        p.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) { model.shown = true }
        }
        scheduleHide()
    }

    /// Diagnostics: saves the pop-up as a PNG, then quits.
    static func snapshot(to path: String, after seconds: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            if let v = panel?.contentView { PreviewWindow.snapshot(v, to: path) }
            NSApp.terminate(nil)
        }
    }

    static func update(percent: Int) {
        guard model.shown else { return }
        withAnimation(.snappy) { model.percent = percent }
        scheduleHide()
    }

    static func hideIfShown() { if model.shown { hide() } }

    private static func scheduleHide() {
        hideWork?.cancel()
        let w = DispatchWorkItem { hide() }
        hideWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: w)
    }

    static func hide() {
        if model.hovering { scheduleHide(); return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { model.shown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            if !model.shown { panel?.orderOut(nil) }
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
        let host = NSHostingView(rootView: VolumeToastView(model: model))
        host.frame = NSRect(origin: .zero, size: size)
        p.contentView = host
        return p
    }
}

final class VolumeToastModel: ObservableObject {
    @Published var shown = false
    @Published var hovering = false
    @Published var percent = 0
    @Published var limit = VolumeGuard.defaultLimit
}

struct VolumeToastView: View {
    @ObservedObject var model: VolumeToastModel

    var body: some View {
        let s = model.shown
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(Color.orange.opacity(0.18))
                Image(systemName: "ear.trianglebadge.exclamationmark")
                    .font(.system(size: 20, weight: .semibold)).foregroundStyle(.orange)
                    .symbolEffect(.pulse, options: .repeating, isActive: s)
            }
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("Volume is high").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                    Text("\(model.percent)%").font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.orange).contentTransition(.numericText())
                }
                Text("Listening above \(model.limit)% for long periods can harm your hearing.")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.65))
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Button {
                VolumeGuard.shared.lowerToLimit()
                VolumeToast.hide()
            } label: {
                Text("Lower to \(model.limit)%").font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Capsule().fill(Color.white.opacity(0.14)))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .frame(width: 410, height: 76)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.black)
            .shadow(color: .black.opacity(0.35), radius: 16, y: 8))
        .scaleEffect(s ? (model.hovering ? 1.02 : 1) : 0.6, anchor: .top)
        .opacity(s ? 1 : 0)
        .offset(y: s ? 0 : -24)
        .onHover { h in withAnimation(.snappy) { model.hovering = h } }
        .onTapGesture { VolumeToast.hide() }
        .frame(width: VolumeToast.size.width, height: VolumeToast.size.height, alignment: .top)
        .environment(\.colorScheme, .dark)
    }
}
