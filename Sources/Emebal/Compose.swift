import AppKit
import SwiftUI

/// The draft and Claude's finished text, in the Compose window. The draft
/// stays while Emebal runs, so closing the window loses nothing.
@MainActor
@Observable
final class ComposeModel {
    var draft = ""
    /// The message the user is answering, in the Reply To box, or empty.
    var replyTo = ""
    /// Changes when the draft should take the keyboard focus.
    private(set) var draftFocusRequest = 0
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

    /// Writing a reply: the Reply To box has a message.
    var isReplying: Bool {
        !replyTo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Empties the Reply To box: Compose writes from the draft alone again.
    func clearReplyTo() {
        replyTo = ""
        draftFocusRequest += 1
    }

    /// After the format, tone or language changed: writes the result again
    /// with the new setting, if there's one to update.
    func settingsChanged() {
        guard result != nil else { return }
        compose()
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
        let message = isReplying ? replyTo.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        // "Same as Message": the message's language, named for Claude so an
        // English draft doesn't pull the reply into English.
        let language = settings.composeLanguage ?? message.flatMap(Self.language(of:))
        let model = settings.claudeModel
        task = Task {
            do {
                let answer = try await ClaudeTranslator.compose(
                    draft, format: format, tone: tone, replyingTo: message, language: language, model: model,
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

    /// The language Compose can write that `text` is in, if it's detected.
    static func language(of text: String) -> TargetLanguage? {
        guard let detected = LanguageDetection.detect(text) else { return nil }
        return TargetLanguage.all.first { LanguageDetection.isSame($0.localeLanguage, detected) }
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
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.title = String(localized: "Compose")
            // Like the translation panel: the header has its own close button
            // (✕, or Esc). The title stays for Mission Control and VoiceOver,
            // and the window stays titled for its corners, shadow and resizing.
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                window.standardWindowButton(button)?.isHidden = true
            }
            window.isMovableByWindowBackground = true
            // With a full-size content view, the frame includes the title bar
            // but the layout rect doesn't.
            let titlebarHeight = window.frame.height - window.contentLayoutRect.height
            window.contentMinSize = NSSize(width: 640, height: 360)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: ComposeView(model: model, settings: .shared, titlebarHeight: titlebarHeight))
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
            case ("w", false): #selector(NSWindow.close)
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
    @FocusState private var isReplyToFocused: Bool
    /// Whether the editor being typed in shows any text, counting Japanese
    /// still being typed, before it's confirmed with Return: that's not in
    /// `model` yet, but the placeholder must go as soon as it shows.
    @State private var isTypingInEditor = false
    /// The header is drawn inside the transparent title bar.
    var titlebarHeight: CGFloat = 0
    @State private var placeholderHeight: CGFloat = 0

    var body: some View {
        VStack(spacing: 12) {
            header
            columns
        }
        .padding([.horizontal, .bottom], 16)
        // 12 points from the top of the window, as in the translation panel.
        .padding(.top, 12 - titlebarHeight)
        .frame(minWidth: 640, maxWidth: .infinity, minHeight: 360, maxHeight: .infinity)
        .animation(.snappy(duration: 0.2), value: model.isReplying)
        .onAppear { isDraftFocused = true }
        .onChange(of: model.draftFocusRequest) { isDraftFocused = true }
        .onReceive(NotificationCenter.default.publisher(for: NSTextStorage.didProcessEditingNotification)) { notification in
            guard let storage = notification.object as? NSTextStorage,
                  let editor = NSApplication.shared.windows.lazy.compactMap({ $0.firstResponder as? NSTextView }).first(where: { $0.textStorage === storage }),
                  editor.window?.contentView is NSHostingView<ComposeView>
            else { return }
            isTypingInEditor = storage.length > 0
        }
        .onChange(of: isDraftFocused) { isTypingInEditor = false }
        .onChange(of: isReplyToFocused) { isTypingInEditor = false }
        .onChange(of: settings.composeFormat) { model.settingsChanged() }
        .onChange(of: settings.composeTone) { model.settingsChanged() }
        .onChange(of: settings.composeLanguageID) { model.settingsChanged() }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(nsImage: MenuBarIcon.compose)
                .resizable()
                .frame(width: 17, height: 17)
                .foregroundStyle(.primary)
                .padding(.trailing, 4)
                .accessibilityHidden(true)
            Text("Compose")
                .fontWeight(.medium)
            Spacer()
            CloseButton { NSApplication.shared.keyWindow?.close() }
        }
        .font(.system(size: 14))
    }

    private var columns: some View {
        HStack(alignment: .top, spacing: 12) {
            // What the user gives Claude.
            VStack(spacing: 12) {
                replyToBox
                ComposePane(title: model.isReplying ? "Draft Reply" : "Draft", hint: "(in the language you want)") {
                    draftEditor
                } footer: {
                    Spacer()
                    Text(verbatim: "⌘↩")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Button("Compose", action: model.compose)
                        .keyboardShortcut(.return, modifiers: .command)
                        .buttonStyle(ClayButtonStyle())
                        .disabled(!model.canCompose)
                }
            }
            .frame(maxWidth: .infinity)
            // How it comes out, with the settings that shape it on top.
            ComposePane(title: "Result", isWorking: model.isWorking) {
                ScrollView {
                    result
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 5)
                }
            } accessory: {
                resultSettings
            } footer: {
                if model.result != nil {
                    ClaudeUsageLabel(usage: model.usage, isUnavailable: model.isUsageUnavailable)
                }
                Spacer()
                Button("Copy") {
                    guard let text = model.finishedText else { return }
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                }
                .disabled(model.finishedText == nil)
            }
        }
    }

    /// Format, tone and language: compact menus, each with an icon so the
    /// two "Auto"s can't be confused.
    private var resultSettings: some View {
        HStack(spacing: 10) {
            SettingMenu(icon: "doc.text", value: settings.composeFormat.displayName, help: "Format: what to turn the draft into. Auto lets Claude decide; Polish only improves the wording.") {
                Picker("Format", selection: $settings.composeFormat) {
                    ForEach(ComposeFormat.allCases) { format in
                        Text(format.displayName).tag(format)
                        if format == .polish { Divider() }
                    }
                }
            }
            SettingMenu(icon: "theatermasks", value: settings.composeTone.displayName, help: "Tone: how the text sounds. Auto follows the draft, or the message you're replying to.") {
                Picker("Tone", selection: $settings.composeTone) {
                    ForEach(ComposeTone.allCases) { tone in
                        Text(tone.displayName).tag(tone)
                        if tone == .auto { Divider() }
                    }
                }
            }
            SettingMenu(icon: "globe", value: languageName, help: "The language to write in") {
                Picker("Write In", selection: $settings.composeLanguageID) {
                    (model.isReplying ? Text("Same as Message") : Text("Same as Draft")).tag("")
                    Divider()
                    ForEach(TargetLanguage.all) { language in
                        Text(language.displayName).tag(language.id)
                    }
                }
            }
        }
    }

    private var languageName: String {
        if let language = settings.composeLanguage { return language.displayName }
        return model.isReplying ? String(localized: "Same as Message") : String(localized: "Same as Draft")
    }

    /// Always there, but a single line until a message is pasted in.
    private var replyToBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            if model.isReplying {
                HStack {
                    Text("Reply To")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Clear", systemImage: "xmark", action: model.clearReplyTo)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("Clear the message")
                }
            }
            TextEditor(text: $model.replyTo)
                .font(textFont)
                .lineSpacing(settings.textSize.lineSpacing)
                .scrollContentBackground(.hidden)
                .foregroundStyle(.secondary)
                .focused($isReplyToFocused)
                // Tab goes on to the draft, like between fields: a pasted
                // message has no use for a typed tab.
                .onKeyPress(.tab) {
                    isDraftFocused = true
                    return .handled
                }
                .frame(height: replyToEditorHeight)
                .overlay(alignment: .topLeading) {
                    if model.replyTo.isEmpty && !(isReplyToFocused && isTypingInEditor) {
                        Text("Replying to someone? Paste their message here, then write your answer below. (Any language is fine.)")
                            .font(messageFont)
                            .foregroundStyle(.tertiary)
                            .padding(.leading, 5)
                            // Its full height, which the empty box takes,
                            // so a narrow window wraps it instead of cutting it.
                            .fixedSize(horizontal: false, vertical: true)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { placeholderHeight = $0 }
                            .allowsHitTesting(false)
                    }
                }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }

    private var replyToEditorHeight: CGFloat {
        if model.isReplying { return replyToHeight }
        return model.replyTo.isEmpty ? max(lineHeight, placeholderHeight) : lineHeight
    }

    /// One line of text in the editors.
    private var lineHeight: CGFloat {
        (settings.textSize.textPointSize * 1.25 + settings.textSize.lineSpacing).rounded(.up)
    }

    /// About 5 lines; longer messages scroll.
    private var replyToHeight: CGFloat {
        lineHeight * 5
    }

    private var textFont: Font { .system(size: settings.textSize.textPointSize) }
    private var messageFont: Font { .system(size: settings.textSize.messagePointSize) }

    private var draftEditor: some View {
        TextEditor(text: $model.draft)
            .font(textFont)
            .lineSpacing(settings.textSize.lineSpacing)
            .scrollContentBackground(.hidden)
            .focused($isDraftFocused)
            // Shift-Tab goes back to the message; Tab still types a tab,
            // for indented notes.
            .onKeyPress { press in
                // macOS sends Shift-Tab as the back-tab character.
                let isBackTab = press.characters == "\u{19}" || press.key == .tab && press.modifiers.contains(.shift)
                guard isBackTab else { return .ignored }
                isReplyToFocused = true
                return .handled
            }
            .overlay(alignment: .topLeading) {
                if model.draft.isEmpty && !(isDraftFocused && isTypingInEditor) {
                    // Where the editor's first line starts.
                    (model.isReplying
                        ? Text("Type what you want to answer, even as rough notes. Claude turns it into a finished reply.")
                        : Text("Type rough notes, a list of ideas or a quick draft. Claude turns it into finished text."))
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

/// A quiet menu for the Result card's header: an icon, the current value
/// and a chevron, only as wide as the value. The choices are an inline
/// picker, so the current one has a checkmark.
private struct SettingMenu<Content: View>: View {
    let icon: String
    let value: String
    let help: LocalizedStringKey
    @ViewBuilder let content: () -> Content

    var body: some View {
        Menu {
            content()
                .pickerStyle(.inline)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                Text(value)
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .controlSize(.small)
        .fixedSize()
        .help(help)
    }
}

/// A card with a title, its content, and buttons at the bottom right, like
/// the cards of the translation panel.
private struct ComposePane<Content: View, Accessory: View, Footer: View>: View {
    let title: LocalizedStringKey
    /// A hint after the title, lighter, e.g. "any language".
    var hint: LocalizedStringKey?
    var isWorking = false
    @ViewBuilder let content: () -> Content
    @ViewBuilder let accessory: () -> Accessory
    @ViewBuilder let footer: () -> Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // When the accessory needs the room, the title gives way.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    if let hint {
                        Text(hint)
                            .font(.subheadline)
                            .foregroundStyle(.tertiary)
                    }
                    progress
                    Spacer(minLength: 8)
                    accessory()
                }
                HStack(alignment: .firstTextBaseline) {
                    progress
                    Spacer(minLength: 0)
                    accessory()
                }
            }
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            if Footer.self != EmptyView.self {
                HStack(spacing: 8) {
                    footer()
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder
    private var progress: some View {
        if isWorking {
            ProgressView()
                .controlSize(.mini)
                .transition(.opacity)
        }
    }
}

extension ComposePane where Accessory == EmptyView {
    init(
        title: LocalizedStringKey,
        hint: LocalizedStringKey? = nil,
        isWorking: Bool = false,
        @ViewBuilder content: @escaping () -> Content,
        @ViewBuilder footer: @escaping () -> Footer
    ) {
        self.init(title: title, hint: hint, isWorking: isWorking, content: content, accessory: { EmptyView() }, footer: footer)
    }
}
