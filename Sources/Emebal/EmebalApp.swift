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
    private var monitor: DoubleCopyMonitor?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let monitor = DoubleCopyMonitor { [weak self] text in
            self?.translate(text, trigger: .shortcut)
        }
        monitor.start()
        self.monitor = monitor
        AppSettings.shared.updateReadyClaude()
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Don't leave a waiting Claude Code behind.
        ReadyClaude.shared.stop()
    }

    func translateClipboard() {
        guard let text = NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !text.isEmpty
        else { return }
        translate(text, trigger: .menu)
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
