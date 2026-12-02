import AppKit
import SwiftUI

/// The draft and Claude's finished text, in the Compose window. The draft
/// stays while Emebal runs, so closing the window loses nothing.
@MainActor
@Observable
final class ComposeModel {
    var draft = ""
    /// Nil until the first Compose.
    private(set) var result: TranslationState?
    /// The plan usage Claude Code reported, as in the translation panel.
    private(set) var usage: ClaudeUsage? = ClaudeUsage.recent
    private(set) var isUsageUnavailable = false
    private let settings: AppSettings
    private var task: Task<Void, Never>?

    init(settings: AppSettings) {
        self.settings = settings
    }

    var canCompose: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var isWorking: Bool {
        switch result {
        case .loading, .partial: true
        default: false
        }
    }

    /// The finished text, once complete.
    var finishedText: String? {
        if case .done(let text) = result { return text }
        return nil
    }

    /// Asks Claude for the finished text, replacing any earlier one.
    func compose() {
        guard canCompose else { return }
        task?.cancel()
        result = .loading
        isUsageUnavailable = false
        let draft = draft
        let format = settings.composeFormat
        let tone = settings.composeTone
        let language = settings.composeLanguage
        let model = settings.claudeModel
        task = Task {
            do {
                let answer = try await ClaudeTranslator.compose(
                    draft, format: format, tone: tone, language: language, model: model,
                    onUsage: { usage in
                        Task { @MainActor [weak self] in self?.updateUsage(usage) }
                    },
                    onText: { written in
                        Task { @MainActor [weak self] in self?.showPartialText(written) }
                    }
                )
                guard !Task.isCancelled else { return }
                result = .done(answer.text)
                if let usage = answer.usage {
                    updateUsage(usage)
                } else {
                    isUsageUnavailable = true
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                result = TranslationState(claudeError: error)
                isUsageUnavailable = true
            }
        }
    }

    private func showPartialText(_ written: String) {
        switch result {
        case .loading, .partial:
            result = .partial(written.trimmingCharacters(in: .whitespacesAndNewlines))
        default:
            break
        }
    }

    private func updateUsage(_ usage: ClaudeUsage) {
        self.usage = usage
        ClaudeUsage.lastKnown = usage
    }
}

/// The Compose window, opened from the menu: type rough notes, a list of
/// ideas or a draft, and Claude turns it into finished text.
@MainActor
final class ComposeWindow {
    private var window: NSWindow?
    private let model = ComposeModel(settings: .shared)

    func show() {
        if window == nil {
            let window = EditingWindow(
                contentRect: NSRect(x: 0, y: 0, width: 880, height: 540),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.title = String(localized: "Compose")
            window.contentMinSize = NSSize(width: 640, height: 360)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: ComposeView(model: model, settings: .shared))
            // Opens where the user last left it, at the size they gave it.
            if !window.setFrameUsingName(Self.frameName) {
                window.centerOnScreenUnderMouse()
            }
            window.setFrameAutosaveName(Self.frameName)
            self.window = window
        }
        // Emebal is a menu-bar app: it must become active for its window to
        // come to the front.
        NSApplication.shared.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private static let frameName = "Compose"
}

/// A window with the usual editing shortcuts. Emebal lives in the menu bar
/// and has no Edit menu, which is where macOS normally finds them.
private final class EditingWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command || flags == [.command, .shift], let key = event.charactersIgnoringModifiers?.lowercased() {
            let action: Selector? = switch (key, flags.contains(.shift)) {
            case ("x", false): #selector(NSText.cut(_:))
            case ("c", false): #selector(NSText.copy(_:))
            case ("v", false): #selector(NSText.paste(_:))
            case ("a", false): #selector(NSText.selectAll(_:))
            case ("z", false): Selector(("undo:"))
            case ("z", true): Selector(("redo:"))
            case ("w", false): #selector(NSWindow.performClose(_:))
            default: nil
            }
            if let action, NSApplication.shared.sendAction(action, to: nil, from: self) {
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

struct ComposeView: View {
    @Bindable var model: ComposeModel
    @Bindable var settings: AppSettings
    @FocusState private var isDraftFocused: Bool

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Picker("Format", selection: $settings.composeFormat) {
                    ForEach(ComposeFormat.allCases) { format in
                        Text(format.displayName).tag(format)
                    }
                }
                .pickerStyle(.segmented)
                .fixedSize()
                .help("What to turn the draft into. Auto lets Claude decide from the draft; Polish only improves the wording.")
                Spacer()
                Picker("Tone", selection: $settings.composeTone) {
                    ForEach(ComposeTone.allCases) { tone in
                        Text(tone.displayName).tag(tone)
                        if tone == .auto { Divider() }
                    }
                }
                .fixedSize()
                .help("How the text sounds. Auto follows the draft.")
                Picker("Write In", selection: $settings.composeLanguageID) {
                    Text("Same as Draft").tag("")
                    Divider()
                    ForEach(TargetLanguage.all) { language in
                        Text(language.displayName).tag(language.id)
                    }
                }
                .fixedSize()
            }

            HStack(alignment: .top, spacing: 12) {
                ComposePane(title: "Draft") {
                    draftEditor
                } footer: {
                    Text(verbatim: "⌘↩")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Button("Compose", action: model.compose)
                        .keyboardShortcut(.return, modifiers: .command)
                        .buttonStyle(.borderedProminent)
                        .disabled(!model.canCompose)
                }
                ComposePane(title: "Result", isWorking: model.isWorking) {
                    ScrollView {
                        result
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 5)
                    }
                } accessory: {
                    if model.result != nil {
                        ClaudeUsageLabel(usage: model.usage, isUnavailable: model.isUsageUnavailable)
                    }
                } footer: {
                    Button("Copy") {
                        guard let text = model.finishedText else { return }
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                    }
                    .disabled(model.finishedText == nil)
                }
            }
        }
        .padding(16)
        .frame(minWidth: 640, maxWidth: .infinity, minHeight: 360, maxHeight: .infinity)
        .onAppear { isDraftFocused = true }
        .onExitCommand { NSApplication.shared.keyWindow?.close() }
    }

    private var textFont: Font { .system(size: settings.textSize.textPointSize) }
    private var messageFont: Font { .system(size: settings.textSize.messagePointSize) }

    private var draftEditor: some View {
        TextEditor(text: $model.draft)
            .font(textFont)
            .lineSpacing(settings.textSize.lineSpacing)
            .scrollContentBackground(.hidden)
            .focused($isDraftFocused)
            .overlay(alignment: .topLeading) {
                if model.draft.isEmpty {
                    // Where the editor's first line starts.
                    Text("Type rough notes, a list of ideas or a quick draft. Claude turns it into finished text.")
                        .font(messageFont)
                        .foregroundStyle(.tertiary)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
            }
    }

    @ViewBuilder
    private var result: some View {
        switch model.result {
        case nil:
            Text("The finished text appears here.")
                .font(messageFont)
                .foregroundStyle(.tertiary)
        case .loading:
            Text("Composing…")
                .font(messageFont)
                .foregroundStyle(.secondary)
        case .partial(let text), .done(let text):
            Text(text)
                .font(textFont)
                .lineSpacing(settings.textSize.lineSpacing)
                .textSelection(.enabled)
        case .failed(let message), .needsDownload(let message):
            Text(message)
                .font(messageFont)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        case .needsClaudeSetup(let setup):
            ClaudeSetupView(setup: setup, font: messageFont)
        }
    }
}

/// A card with a title, its content, and buttons at the bottom right, like
/// the cards of the translation panel.
private struct ComposePane<Content: View, Accessory: View, Footer: View>: View {
    let title: LocalizedStringKey
    var isWorking = false
    @ViewBuilder let content: () -> Content
    @ViewBuilder let accessory: () -> Accessory
    @ViewBuilder let footer: () -> Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                if isWorking {
                    ProgressView()
                        .controlSize(.mini)
                        .transition(.opacity)
                }
                Spacer(minLength: 8)
                accessory()
            }
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            HStack(spacing: 8) {
                Spacer()
                footer()
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }
}

extension ComposePane where Accessory == EmptyView {
    init(
        title: LocalizedStringKey,
        isWorking: Bool = false,
        @ViewBuilder content: @escaping () -> Content,
        @ViewBuilder footer: @escaping () -> Footer
    ) {
        self.init(title: title, isWorking: isWorking, content: content, accessory: { EmptyView() }, footer: footer)
    }
}
