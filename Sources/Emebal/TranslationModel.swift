import AppKit
import Foundation
import Observation
import Translation

enum TranslationState: Equatable {
    case loading
    /// Claude is still writing: the translation so far.
    case partial(String)
    case done(String)
    case failed(String)
    /// Apple supports the pair, but the languages aren't downloaded yet.
    case needsDownload(String)
    /// Claude Code must be installed or signed in first.
    case needsClaudeSetup(ClaudeSetup)
}

enum ClaudeSetup: Equatable {
    case install
    case signIn
}

extension TranslationState {
    /// What to show when a Claude request fails.
    init(claudeError error: Error) {
        switch error as? ClaudeTranslator.Failure {
        case .notInstalled: self = .needsClaudeSetup(.install)
        case .notSignedIn: self = .needsClaudeSetup(.signIn)
        default: self = .failed(error.localizedDescription)
        }
    }
}

/// One translation request: the copied text and the result of each engine.
@MainActor
@Observable
final class TranslationModel {
    let text: String
    let sourceLanguage: Locale.Language?
    /// The original in romaji, under it, when it's Japanese.
    let romaji: String?
    /// The romaji's height as the user dragged it; nil shows 3 lines, so
    /// the original stays readable.
    var romajiHeight: CGFloat?
    private let settings: AppSettings

    var appleState: TranslationState = .loading
    var claudeState: TranslationState = .loading
    /// The plan usage Claude Code reported: the last known one at first, if
    /// recent, then this translation's, as soon as it arrives.
    var claudeUsage: ClaudeUsage? = ClaudeUsage.recent
    /// True when this translation finished without reporting any usage (an
    /// API key has no plan limits, or Claude failed): nothing will come, so
    /// the panel stops waiting for it.
    var isClaudeUsageUnavailable = false
    /// Changing it makes SwiftUI's `.translationTask` run Apple's translation.
    var appleConfiguration: TranslationSession.Configuration?
    /// Counts Apple translation requests. When the target language changes
    /// quickly, results and checks from an earlier request are ignored.
    @ObservationIgnored private(set) var appleRequest = 0

    private var claudeTask: Task<Void, Never>?

    init(text: String, settings: AppSettings) {
        self.text = text
        let sourceLanguage = LanguageDetection.detect(text)
        self.sourceLanguage = sourceLanguage
        self.romaji = sourceLanguage?.languageCode == .japanese ? Romaji.of(text) : nil
        self.settings = settings
    }

    var target: TargetLanguage { settings.targetLanguage }
    var isAppleEnabled: Bool { settings.isAppleEnabled }
    var isClaudeEnabled: Bool { settings.isClaudeEnabled }
    var isSourceShown: Bool { settings.isSourceShown }
    var textSize: TextSize { settings.textSize }

    var sourceName: String {
        sourceLanguage.map { LanguageDetection.displayName(of: $0) } ?? String(localized: "Unknown language")
    }

    /// The panel restarts the translations when the target actually changes
    /// (see `TranslationView`), so picking the current language again, here
    /// or in the menu bar, does nothing.
    func setTarget(_ language: TargetLanguage) {
        settings.targetLanguageID = language.id
    }

    /// Starts (or restarts, after a language change) both engines.
    func start() {
        if isAppleEnabled { startApple() }
        if isClaudeEnabled { startClaude() }
    }

    func cancel() {
        claudeTask?.cancel()
    }

    // MARK: Apple

    private func startApple() {
        appleRequest += 1
        let request = appleRequest
        appleState = .loading
        guard let source = sourceLanguage else {
            appleState = .failed(String(localized: "Couldn't detect the language of this text."))
            return
        }
        if LanguageDetection.isSame(source, target.localeLanguage) {
            appleState = .done(text)
            return
        }
        let target = target.localeLanguage
        Task {
            let unavailable = await appleUnavailability(from: source, to: target)
            // The user picked another language in the meantime.
            guard request == appleRequest else { return }
            if let unavailable {
                appleState = unavailable
            } else {
                requestAppleTranslation(from: source, to: target)
            }
        }
    }

    /// What to show when Apple can't translate the pair right now, or nil
    /// when its languages are installed.
    private func appleUnavailability(from source: Locale.Language, to target: Locale.Language) async -> TranslationState? {
        switch await LanguageAvailability().status(from: source, to: target) {
        case .installed:
            nil
        case .supported:
            .needsDownload(
                String(localized: "Apple needs to download \(LanguageDetection.name(of: source)) → \(LanguageDetection.name(of: target)) once to translate on this Mac.")
            )
        case .unsupported:
            .failed(String(localized: "Apple can't translate \(LanguageDetection.name(of: source)) to \(LanguageDetection.name(of: target))."))
        @unknown default:
            .failed(String(localized: "Apple Translation isn't available."))
        }
    }

    /// Starts Apple's translation anyway: the framework then shows its own
    /// prompt to download the missing languages.
    func downloadAppleLanguages() {
        guard let source = sourceLanguage else { return }
        appleRequest += 1
        appleState = .loading
        // The panel doesn't take focus, but the download prompt needs the app
        // to be active to appear.
        NSApplication.shared.activate()
        requestAppleTranslation(from: source, to: target.localeLanguage)
    }

    /// Makes the view's `.translationTask` run. It only runs when the
    /// configuration changes, so asking again for the same languages (for
    /// example back to English after trying Japanese) must invalidate the
    /// current one instead of setting an equal one, which would do nothing.
    func requestAppleTranslation(from source: Locale.Language, to target: Locale.Language) {
        if appleConfiguration?.source == source, appleConfiguration?.target == target {
            appleConfiguration?.invalidate()
        } else {
            appleConfiguration = TranslationSession.Configuration(source: source, target: target)
        }
    }

    /// Receives Apple's result from the view's `.translationTask`, unless a
    /// newer request started since.
    func setAppleState(_ state: TranslationState, for request: Int) {
        guard request == appleRequest else { return }
        appleState = state
    }

    /// Sets the state directly, for previews and tests.
    func setAppleState(_ state: TranslationState) {
        appleState = state
    }

    // MARK: Claude

    private func startClaude() {
        claudeTask?.cancel()
        claudeState = .loading
        isClaudeUsageUnavailable = false
        let text = text
        let target = target
        let model = settings.claudeModel
        claudeTask = Task {
            do {
                let result = try await ClaudeTranslator.translate(
                    text, into: target, model: model,
                    onUsage: { usage in
                        Task { @MainActor [weak self] in self?.updateUsage(usage) }
                    },
                    onText: { written in
                        Task { @MainActor [weak self] in self?.showPartialText(written) }
                    }
                )
                guard !Task.isCancelled else { return }
                claudeState = .done(result.text)
                if let usage = result.usage {
                    updateUsage(usage)
                } else {
                    isClaudeUsageUnavailable = true
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                claudeState = TranslationState(claudeError: error)
                isClaudeUsageUnavailable = true
            }
        }
    }

    /// Shows the text as Claude writes it, until the final one arrives (a
    /// late piece never replaces it).
    private func showPartialText(_ written: String) {
        switch claudeState {
        case .loading, .partial:
            claudeState = .partial(written.trimmingCharacters(in: .whitespacesAndNewlines))
        default:
            break
        }
    }

    private func updateUsage(_ usage: ClaudeUsage) {
        claudeUsage = usage
        ClaudeUsage.lastKnown = usage
    }
}
