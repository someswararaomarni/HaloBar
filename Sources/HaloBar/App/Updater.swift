import AppKit
import Foundation
import UserNotifications

/// Checks GitHub Releases for a newer HaloBar and installs it, through Homebrew when HaloBar was installed
/// with `brew install --cask`, otherwise by downloading the release zip and swapping the app in place.
@Observable
final class Updater {
    static let shared = Updater()
    static let repo = "someswararaomarni/HaloBar"

    enum Phase: Equatable { case idle, installing(String), failed(String) }

    struct Release: Equatable {
        let version: String
        let zipURL: URL
        let pageURL: URL
    }

    private(set) var available: Release?
    private(set) var phase: Phase = .idle
    /// Result of a check started from "Check for Updates…", shown next to that row for a few seconds.
    private(set) var manualStatus: String?
    private var lastCheck: Date = .distantPast
    private var timer: Timer?

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// The Caskroom folder exists only for Homebrew installs.
    static var brewPath: String? {
        for prefix in ["/opt/homebrew", "/usr/local"] {
            if FileManager.default.fileExists(atPath: "\(prefix)/Caskroom/halobar"),
               FileManager.default.isExecutableFile(atPath: "\(prefix)/bin/brew") { return "\(prefix)/bin/brew" }
        }
        return nil
    }

    var installedWithBrew: Bool { Self.brewPath != nil }

    func start() {
        guard Bundle.main.bundleIdentifier != nil else { return }   // not when run from `swift run`
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in self?.check() }
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in self?.check() }
    }

    /// Called when the panel opens; checks at most once an hour.
    func checkIfStale() {
        if Date().timeIntervalSince(lastCheck) > 3600 { check() }
    }

    func check(manual: Bool = false) {
        lastCheck = Date()
        if manual { manualStatus = "Checking…" }
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(Self.repo)/releases/latest")!)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("HaloBar", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { data, _, error in
            let release = data.flatMap(Self.parse)
            DispatchQueue.main.async {
                if let release { self.found(release) }
                guard manual else { return }
                if release == nil {
                    self.manualStatus = error == nil ? "Couldn't check" : "Offline"
                } else if self.available != nil {
                    self.manualStatus = nil   // the update card shows instead
                    return
                } else {
                    self.manualStatus = "Up to date"
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.manualStatus = nil }
            }
        }.resume()
    }

    static func parse(_ data: Data) -> Release? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let page = (json["html_url"] as? String).flatMap(URL.init(string:)) else { return nil }
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let assets = json["assets"] as? [[String: Any]] ?? []
        let zip = assets.compactMap { $0["browser_download_url"] as? String }.first { $0.hasSuffix(".zip") }
        guard let zip, let zipURL = URL(string: zip) else { return nil }
        return Release(version: version, zipURL: zipURL, pageURL: page)
    }

    /// Numeric comparison of dotted versions: 1.10.0 > 1.9.2.
    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }

    private func found(_ release: Release) {
        guard Self.isNewer(release.version, than: Self.currentVersion) else { available = nil; return }
        let isNew = available?.version != release.version
        available = release
        LogFile.append("Update available: \(release.version) (running \(Self.currentVersion))")
        let key = "notifiedUpdate"
        if isNew, UserDefaults.standard.string(forKey: key) != release.version {
            UserDefaults.standard.set(release.version, forKey: key)
            let content = UNMutableNotificationContent()
            content.title = "HaloBar \(release.version) is available"
            content.body = "Open HaloBar from the menu bar to update."
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "update", content: content, trigger: nil))
        }
    }

    // MARK: Installing

    func install() {
        guard let release = available, case .idle = phase else { if case .failed = phase { phase = .idle; install() }; return }
        if let brew = Self.brewPath {
            phase = .installing("Updating with Homebrew…")
            // Runs detached: Homebrew quits HaloBar while replacing it, then the script reopens it.
            runDetached("""
            "\(brew)" update --quiet >/dev/null 2>&1
            "\(brew)" upgrade --cask halobar >> "$HOME/Library/Logs/HaloBar.log" 2>&1
            sleep 1
            open -b app.halobar.HaloBar
            """)
            // If brew failed or found nothing, HaloBar is still running; say so after a while.
            DispatchQueue.main.asyncAfter(deadline: .now() + 180) { [weak self] in
                if case .installing = self?.phase { self?.phase = .failed("Homebrew didn't finish. Try `brew upgrade --cask halobar`.") }
            }
        } else {
            downloadAndReplace(release)
        }
    }

    private func downloadAndReplace(_ release: Release) {
        phase = .installing("Downloading \(release.version)…")
        URLSession.shared.downloadTask(with: release.zipURL) { file, response, error in
            DispatchQueue.main.async {
                guard let file, (response as? HTTPURLResponse)?.statusCode == 200 else {
                    self.phase = .failed(error?.localizedDescription ?? "Download failed")
                    return
                }
                do { try self.replace(with: file) } catch { self.phase = .failed(error.localizedDescription) }
            }
        }.resume()
    }

    struct UpdateError: LocalizedError { let errorDescription: String? }

    private func replace(with zip: URL) throws {
        phase = .installing("Installing…")
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("HaloBarUpdate-\(UUID().uuidString)")
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        unzip.arguments = ["-x", "-k", zip.path, work.path]
        try unzip.run()
        unzip.waitUntilExit()
        let newApp = work.appendingPathComponent("HaloBar.app")
        guard unzip.terminationStatus == 0,
              Bundle(url: newApp)?.bundleIdentifier == Bundle.main.bundleIdentifier else {
            throw UpdateError(errorDescription: "The download isn't a HaloBar app")
        }
        let target = Bundle.main.bundlePath
        guard fm.isWritableFile(atPath: (target as NSString).deletingLastPathComponent) else {
            throw UpdateError(errorDescription: "Can't write to \((target as NSString).deletingLastPathComponent)")
        }
        // Wait for this process to quit, swap the bundle, clear quarantine, relaunch.
        runDetached("""
        while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.2; done
        rm -rf "\(target)"
        mv "\(newApp.path)" "\(target)"
        xattr -dr com.apple.quarantine "\(target)" 2>/dev/null
        open "\(target)"
        rm -rf "\(work.path)"
        """)
        NSApp.terminate(nil)
    }

    private func runDetached(_ script: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = ["-c", "nohup /bin/zsh -c '\(script.replacingOccurrences(of: "'", with: "'\\''"))' >/dev/null 2>&1 &"]
        try? p.run()
    }
}
