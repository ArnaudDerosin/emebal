import AppKit
import SwiftUI

@main
struct EmebalApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var settings = AppSettings.shared
    @State private var loginItem = LoginItem.shared

    var body: some Scene {
        MenuBarExtra {
            MenuPanel(
                settings: settings,
                loginItem: loginItem,
                onTranslateClipboard: { appDelegate.translateClipboard() },
                onTranslateScreen: { appDelegate.translateScreen() },
                onShowStats: { appDelegate.showStats() },
                onCompose: { appDelegate.showCompose() }
            )
        } label: {
            Image(nsImage: MenuBarIcon.image)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let panel = TranslationPanel()
    private let statsWindow = StatsWindow()
    private let composeWindow = ComposeWindow()
    private let screenTranslator = ScreenTranslator()
    private var monitor: DoubleCopyMonitor?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Opening Emebal again (for example clicking Open Anyway twice) would
        // start a second copy with a second menu-bar icon and shortcut. Only the
        // current user's apps are listed, so a copy in another account is fine.
        let others = NSRunningApplication
            .runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .filter { $0 != .current }
        if !others.isEmpty {
            NSApp.terminate(nil)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let monitor = DoubleCopyMonitor { [weak self] text in
            self?.translate(text, trigger: .shortcut)
        }
        monitor.start()
        self.monitor = monitor
        AppSettings.shared.updateReadyClaude()
        GlobalShortcut.shared.onPress = { [weak self] in self?.translateScreen() }
        GlobalShortcut.shared.update(AppSettings.shared.screenShortcut)
        UpdateChecker.shared.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Don't leave a waiting Claude Code behind.
        ReadyClaude.shared.stop()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        // Only the last link counts: one panel shows one translation.
        guard let link = urls.lazy.compactMap(TranslateLink.init(url:)).last else { return }
        switch link {
        case .text(let text):
            translate(text, trigger: .url)
        case .clipboard:
            guard let text = clipboardText() else { return }
            translate(text, trigger: .url)
        }
    }

    func translateClipboard() {
        guard let text = clipboardText() else { return }
        translate(text, trigger: .menu)
    }

    private func clipboardText() -> String? {
        guard let text = NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !text.isEmpty
        else { return nil }
        return text
    }

    func translateScreen() {
        screenTranslator.start()
    }

    func showStats() {
        statsWindow.show()
    }

    func showCompose() {
        composeWindow.show()
    }

    private func translate(_ text: String, trigger: TranslationTrigger) {
        let model = panel.show(text: text, settings: AppSettings.shared)
        UsageLog.shared.record(UsageEntry(
            text: text,
            source: model.sourceLanguage,
            target: model.target,
            trigger: trigger
        ))
    }
}
