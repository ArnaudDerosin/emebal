import AppKit
import Foundation
import Observation

/// Finds out whether a newer Emebal is out, from the releases published on
/// GitHub, and offers it in the update window. It only asks GitHub's public
/// API for the latest release: no account, and nothing about the user or
/// their text is sent. GitHub sees the request like any visit to a web page.
/// Downloading and installing stay with the user (Download opens the release
/// page).
@MainActor
@Observable
final class UpdateChecker {
    static let shared = UpdateChecker()

    private(set) var isChecking = false
    /// The latest release, when it's newer than this copy of Emebal. Kept
    /// between launches.
    private(set) var available: Release?

    struct Release: Equatable, Codable {
        let version: String
        let url: URL
        /// The release's notes, in Markdown, as on GitHub.
        var notes: String = ""
    }

    private let defaults = UserDefaults.standard
    private let window = UpdateWindow()
    private var loop: Task<Void, Never>?

    private init() {
        if let data = defaults.data(forKey: Keys.latestRelease),
           let release = try? JSONDecoder().decode(Release.self, from: data),
           Self.isNewer(release.version, than: AppInfo.version) {
            available = release
        }
    }

    // MARK: Checking

    /// Soon after launch, then every hour: checks GitHub when the last check
    /// is a day old, and offers the update when it's due.
    func start() {
        loop?.cancel()
        loop = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            while !Task.isCancelled {
                guard let self else { return }
                if self.isCheckDue {
                    await self.check(isManual: false)
                } else if self.isPromptDue {
                    self.showUpdate(activating: false)
                }
                try? await Task.sleep(for: .seconds(60 * 60))
            }
        }
    }

    private var isCheckDue: Bool {
        guard let last = defaults.object(forKey: Keys.lastCheck) as? Date else { return true }
        return Date.now.timeIntervalSince(last) > 24 * 60 * 60
    }

    /// A newer version the user hasn't skipped, and hasn't asked to be
    /// reminded of later today.
    private var isPromptDue: Bool {
        guard let available, !isSkipped(available) else { return false }
        if let remindAfter = defaults.object(forKey: Keys.remindAfter) as? Date, remindAfter > .now {
            return false
        }
        return true
    }

    /// From Check for Updates… in the menu, the window opens even for a
    /// skipped version; automatically, only when it's due.
    /// A check the user asked for always answers in a window: the update,
    /// "You're up to date", or "Couldn't check". An automatic one only shows
    /// an update that's due.
    func check(isManual: Bool = true) async {
        guard !isChecking else { return }
        isChecking = true
        defer { isChecking = false }
        // Activate while the click still counts: after the network wait,
        // macOS may refuse to bring Emebal forward.
        if isManual { NSApplication.shared.activate() }
        do {
            let release = try await Self.fetchLatestRelease()
            defaults.set(Date.now, forKey: Keys.lastCheck)
            defaults.set(try? JSONEncoder().encode(release), forKey: Keys.latestRelease)
            available = Self.isNewer(release.version, than: AppInfo.version) ? release : nil
            if isManual {
                if available != nil {
                    showUpdate()
                } else {
                    window.showResult(.upToDate, current: AppInfo.version)
                }
            } else if isPromptDue {
                showUpdate(activating: false)
            }
        } catch {
            if isManual {
                window.showResult(.failed, current: AppInfo.version)
            }
        }
    }

    // MARK: The update window

    /// Automatically, the window comes up without taking the keyboard from
    /// what the user is typing.
    func showUpdate(activating: Bool = true) {
        guard let available else { return }
        window.show(release: available, current: AppInfo.version, activating: activating)
    }

    func isSkipped(_ release: Release) -> Bool {
        defaults.string(forKey: Keys.skippedVersion) == release.version
    }

    func closeWindow() {
        window.close()
    }

    func download() {
        guard let available else { return }
        NSWorkspace.shared.open(available.url)
        window.close()
    }

    /// Not offered again until a newer version, or Check for Updates….
    func skip() {
        guard let available else { return }
        defaults.set(available.version, forKey: Keys.skippedVersion)
        window.close()
    }

    /// Offered again in a day.
    func remindLater() {
        defaults.set(Date.now.addingTimeInterval(24 * 60 * 60), forKey: Keys.remindAfter)
        window.close()
    }

    // MARK: GitHub

    private static let latestReleaseURL = URL(string: "https://api.github.com/repos/ArnaudDerosin/emebal/releases/latest")!

    private static func fetchLatestRelease() async throws -> Release {
        var request = URLRequest(url: latestReleaseURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        // GitHub asks for a User-Agent; only the app's name and version.
        request.setValue("Emebal/\(AppInfo.version)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try release(from: data)
    }

    /// The version, page and notes of a release from GitHub's answer. The
    /// page must be on github.com: it's opened in the browser.
    static func release(from data: Data) throws -> Release {
        struct Answer: Decodable {
            let tag_name: String
            let html_url: URL
            let body: String?
        }
        let answer = try JSONDecoder().decode(Answer.self, from: data)
        guard answer.html_url.scheme == "https", answer.html_url.host() == "github.com" else {
            throw URLError(.badURL)
        }
        let version = answer.tag_name.hasPrefix("v") ? String(answer.tag_name.dropFirst()) : answer.tag_name
        return Release(version: version, url: answer.html_url, notes: answer.body ?? "")
    }

    /// "0.10.0" is newer than "0.9.1". A version that isn't numbers, like
    /// "dev" when running from the source, is never older: no update shown.
    static func isNewer(_ version: String, than current: String) -> Bool {
        func parts(_ string: String) -> [Int]? {
            let parts = string.split(separator: ".").map { Int($0) }
            return parts.isEmpty || parts.contains(nil) ? nil : parts.compactMap { $0 }
        }
        guard let new = parts(version), let old = parts(current) else { return false }
        for index in 0..<max(new.count, old.count) {
            let a = index < new.count ? new[index] : 0
            let b = index < old.count ? old[index] : 0
            if a != b { return a > b }
        }
        return false
    }

    private enum Keys {
        static let lastCheck = "updateLastCheck"
        static let latestRelease = "updateLatestRelease"
        static let skippedVersion = "updateSkippedVersion"
        static let remindAfter = "updateRemindAfter"
    }
}
