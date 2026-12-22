import Foundation
import Observation

/// A language the user can translate into.
struct TargetLanguage: Identifiable, Hashable, Sendable {
    /// BCP 47 identifier, e.g. "en", "fr", "zh-Hans".
    let id: String

    /// "French (Français)", shown in menus: see `LanguageDetection.displayName`.
    var displayName: String {
        LanguageDetection.displayName(of: localeLanguage)
    }

    /// The English name ("French", "Japanese"), used in the Claude prompt.
    var englishName: String {
        Locale(identifier: "en").localizedString(forIdentifier: id) ?? id
    }

    var localeLanguage: Locale.Language {
        Locale.Language(identifier: id)
    }

    /// Languages supported by both engines.
    static let all: [TargetLanguage] = [
        "en", "fr", "ja", "de", "es", "it", "pt", "ko", "zh-Hans",
    ].map(TargetLanguage.init(id:))

    /// The first of the Mac's languages that Emebal translates into, or
    /// English: what to translate into before the user picks a language.
    static func preferred(from languages: [String] = Locale.preferredLanguages) -> TargetLanguage {
        for identifier in languages {
            // Maximal, so "zh-TW" is read as Traditional Chinese, not as the
            // Simplified Chinese Emebal translates into.
            let language = Locale.Language(identifier: Locale.Language(identifier: identifier).maximalIdentifier)
            if let match = all.first(where: { LanguageDetection.isSame($0.localeLanguage, language) }) {
                return match
            }
        }
        return TargetLanguage(id: "en")
    }
}

/// Who translates an area of the screen.
enum ScreenEngine: String, CaseIterable, Identifiable, Sendable {
    /// On the Mac, in about a second.
    case apple
    /// Through the user's Claude Code: more natural, a few seconds.
    case claude

    var id: String { rawValue }
}

/// The key combination that opens Translate Screen Area from any app.
enum ScreenShortcut: String, CaseIterable, Identifiable, Sendable {
    /// Next to macOS's screenshot shortcuts (⇧⌘3, ⇧⌘4, ⇧⌘5).
    case shiftCommand2
    case controlShiftCommand2
    case controlOptionCommandT
    case off

    var id: String { rawValue }

    /// As macOS writes it in menus, nil when off.
    var symbols: String? {
        switch self {
        case .shiftCommand2: "⇧⌘2"
        case .controlShiftCommand2: "⌃⇧⌘2"
        case .controlOptionCommandT: "⌃⌥⌘T"
        case .off: nil
        }
    }

    var displayName: String {
        symbols ?? String(localized: "None")
    }
}

enum ClaudeModel: String, CaseIterable, Identifiable, Sendable {
    case sonnet
    case haiku

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .sonnet: String(localized: "Sonnet (most natural)")
        case .haiku: String(localized: "Haiku (lighter)")
        }
    }
}

/// What the Compose window turns a draft into.
enum ComposeFormat: String, CaseIterable, Identifiable, Sendable {
    /// Claude works it out from the draft.
    case auto
    /// Only better wording: the draft keeps its form and length.
    case polish
    case email
    case message
    case document

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: String(localized: "Auto")
        case .polish: String(localized: "Polish")
        case .email: String(localized: "Email")
        case .message: String(localized: "Message")
        case .document: String(localized: "Document")
        }
    }
}

/// The tone the Compose window writes in.
enum ComposeTone: String, CaseIterable, Identifiable, Sendable {
    /// Claude follows the draft's tone.
    case auto
    case casual
    case friendly
    case polite
    case formal

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: String(localized: "Auto")
        case .casual: String(localized: "Casual")
        case .friendly: String(localized: "Friendly")
        case .polite: String(localized: "Polite")
        case .formal: String(localized: "Formal")
        }
    }
}

/// The size of the texts in the panel, chosen in the menu.
enum TextSize: String, CaseIterable, Identifiable, Sendable {
    case small
    case medium
    case large

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .small: String(localized: "Small")
        case .medium: String(localized: "Medium")
        case .large: String(localized: "Large")
        }
    }

    /// The original text and the translations.
    var textPointSize: CGFloat {
        switch self {
        case .small: 14
        case .medium: 16
        case .large: 19
        }
    }

    /// Status and error messages, a little smaller than the texts.
    var messagePointSize: CGFloat {
        switch self {
        case .small: 13
        case .medium: 14
        case .large: 16
        }
    }

    var lineSpacing: CGFloat {
        switch self {
        case .small: 3
        case .medium: 4
        case .large: 5
        }
    }

    /// The panel's default width grows with the text, so lines don't wrap
    /// into narrow columns.
    var widthScale: CGFloat {
        switch self {
        case .small: 0.9
        case .medium: 1
        case .large: 1.15
        }
    }
}

/// User preferences, persisted in UserDefaults.
@MainActor
@Observable
final class AppSettings {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    var targetLanguageID: String {
        didSet { defaults.set(targetLanguageID, forKey: Keys.targetLanguage) }
    }

    var isAppleEnabled: Bool {
        didSet { defaults.set(isAppleEnabled, forKey: Keys.appleEnabled) }
    }

    var isClaudeEnabled: Bool {
        didSet {
            defaults.set(isClaudeEnabled, forKey: Keys.claudeEnabled)
            updateReadyClaude()
        }
    }

    /// Keep a Claude Code started and waiting, for faster translations at the
    /// cost of memory. Off unless the user turns it on.
    var keepsClaudeReady: Bool {
        didSet {
            defaults.set(keepsClaudeReady, forKey: Keys.keepsClaudeReady)
            updateReadyClaude()
        }
    }

    /// Show the copied text in its own column, left of the translations.
    var isSourceShown: Bool {
        didSet { defaults.set(isSourceShown, forKey: Keys.sourceShown) }
    }

    /// Close the panel when the user clicks in another app. Off, the panel
    /// stays until closed (✕ or Esc), so it can be kept aside.
    var closesOnClickOutside: Bool {
        didSet { defaults.set(closesOnClickOutside, forKey: Keys.closesOnClickOutside) }
    }

    var textSize: TextSize {
        didSet { defaults.set(textSize.rawValue, forKey: Keys.textSize) }
    }

    var screenEngine: ScreenEngine {
        didSet { defaults.set(screenEngine.rawValue, forKey: Keys.screenEngine) }
    }

    var screenShortcut: ScreenShortcut {
        didSet {
            defaults.set(screenShortcut.rawValue, forKey: Keys.screenShortcut)
            GlobalShortcut.shared.update(screenShortcut)
        }
    }

    var claudeModel: ClaudeModel {
        didSet {
            defaults.set(claudeModel.rawValue, forKey: Keys.claudeModel)
            updateReadyClaude()
        }
    }

    /// The Compose window's format, kept for next time.
    var composeFormat: ComposeFormat {
        didSet { defaults.set(composeFormat.rawValue, forKey: Keys.composeFormat) }
    }

    /// The Compose window's tone, kept for next time.
    var composeTone: ComposeTone {
        didSet { defaults.set(composeTone.rawValue, forKey: Keys.composeTone) }
    }

    /// The language the Compose window writes in, or empty for the draft's own.
    var composeLanguageID: String {
        didSet { defaults.set(composeLanguageID, forKey: Keys.composeLanguage) }
    }

    var composeLanguage: TargetLanguage? {
        TargetLanguage.all.first { $0.id == composeLanguageID }
    }

    /// Starts, replaces or stops the waiting Claude Code to match the settings.
    func updateReadyClaude() {
        ReadyClaude.shared.update(isEnabled: keepsClaudeReady && isClaudeEnabled, model: claudeModel)
    }

    var targetLanguage: TargetLanguage {
        TargetLanguage.all.first { $0.id == targetLanguageID } ?? TargetLanguage(id: "en")
    }

    private init() {
        targetLanguageID = defaults.string(forKey: Keys.targetLanguage) ?? TargetLanguage.preferred().id
        isAppleEnabled = defaults.object(forKey: Keys.appleEnabled) as? Bool ?? true
        isClaudeEnabled = defaults.object(forKey: Keys.claudeEnabled) as? Bool ?? true
        isSourceShown = defaults.object(forKey: Keys.sourceShown) as? Bool ?? true
        closesOnClickOutside = defaults.object(forKey: Keys.closesOnClickOutside) as? Bool ?? true
        textSize = defaults.string(forKey: Keys.textSize).flatMap(TextSize.init(rawValue:)) ?? .medium
        keepsClaudeReady = defaults.object(forKey: Keys.keepsClaudeReady) as? Bool ?? false
        claudeModel = defaults.string(forKey: Keys.claudeModel).flatMap(ClaudeModel.init(rawValue:)) ?? .sonnet
        screenEngine = defaults.string(forKey: Keys.screenEngine).flatMap(ScreenEngine.init(rawValue:)) ?? .apple
        screenShortcut = defaults.string(forKey: Keys.screenShortcut).flatMap(ScreenShortcut.init(rawValue:)) ?? .shiftCommand2
        composeFormat = defaults.string(forKey: Keys.composeFormat).flatMap(ComposeFormat.init(rawValue:)) ?? .auto
        composeTone = defaults.string(forKey: Keys.composeTone).flatMap(ComposeTone.init(rawValue:)) ?? .auto
        composeLanguageID = defaults.string(forKey: Keys.composeLanguage) ?? ""
    }

    private enum Keys {
        static let targetLanguage = "targetLanguage"
        static let appleEnabled = "appleEnabled"
        static let claudeEnabled = "claudeEnabled"
        static let sourceShown = "sourceShown"
        static let closesOnClickOutside = "closesOnClickOutside"
        static let textSize = "textSize"
        static let keepsClaudeReady = "keepsClaudeReady"
        static let claudeModel = "claudeModel"
        static let screenEngine = "screenEngine"
        static let screenShortcut = "screenShortcut"
        static let composeFormat = "composeFormat"
        static let composeTone = "composeTone"
        static let composeLanguage = "composeLanguage"
    }
}
