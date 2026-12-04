import AppKit
import SwiftUI

/// "A new version of Emebal is available!": what's new, and Download, Remind
/// Me Later or Skip This Version.
@MainActor
final class UpdateWindow {
    private var window: NSWindow?

    enum Result {
        case upToDate
        case failed
    }

    func show(release: UpdateChecker.Release, current: String, activating: Bool) {
        let window = makeWindow()
        present(UpdateView(release: release, current: current, titlebarHeight: titlebarHeight(of: window)), activating: activating)
    }

    /// The answer to Check for Updates… when there's nothing to download.
    func showResult(_ result: Result, current: String) {
        let window = makeWindow()
        present(UpdateResultView(result: result, current: current, titlebarHeight: titlebarHeight(of: window)), activating: true)
    }

    private func makeWindow() -> NSWindow {
        if let window { return window }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 460),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = String(localized: "Software Update")
        // Like Emebal's other windows: the header has its own ✕.
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(button)?.isHidden = true
        }
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        self.window = window
        return window
    }

    /// With a full-size content view, the frame includes the title bar but
    /// the layout rect doesn't.
    private func titlebarHeight(of window: NSWindow) -> CGFloat {
        window.frame.height - window.contentLayoutRect.height
    }

    /// The window takes the view's size. The view draws its header inside the
    /// hidden title bar, so the two fit exactly.
    private func present<Content: View>(_ view: Content, activating: Bool) {
        guard let window else { return }
        let hosting = NSHostingView(rootView: view)
        hosting.sizingOptions = [.preferredContentSize]
        window.contentView = hosting
        window.layoutIfNeeded()
        window.centerOnScreenUnderMouse()
        if activating {
            NSApplication.shared.activate()
            window.makeKeyAndOrderFront(nil)
            // In front of the other apps' windows even if macOS didn't let
            // Emebal become active.
            window.orderFrontRegardless()
        } else {
            // Shown, but the keyboard stays where the user is typing.
            window.orderFrontRegardless()
        }
    }

    func close() {
        window?.close()
    }
}

struct UpdateView: View {
    let release: UpdateChecker.Release
    let current: String
    var titlebarHeight: CGFloat = 0

    private var updates: UpdateChecker { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 56, height: 56)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text("A new version of Emebal is available!")
                        .font(.title3.weight(.semibold))
                    Text("Emebal \(release.version) is now available — you have \(current). Would you like to download it now?")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                CloseButton { updates.remindLater() }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("What's New")
                    .font(.headline)
                ScrollView {
                    ReleaseNotes(markdown: release.notes)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: 260)
            .background(.quinary, in: RoundedRectangle(cornerRadius: 12))

            Text("To update, quit Emebal and replace it in Applications with the new one, then allow it again in Accessibility for ⌘C C.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button("Skip This Version", action: updates.skip)
                Spacer()
                Button("Remind Me Later", action: updates.remindLater)
                Button("Download", action: updates.download)
                    .buttonStyle(ClayButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding([.horizontal, .bottom], 16)
        .padding(.top, 12 - titlebarHeight)
        .frame(width: 560)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// "You're up to date!" or "Couldn't check for updates", with OK.
struct UpdateResultView: View {
    let result: UpdateWindow.Result
    let current: String
    var titlebarHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 56, height: 56)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    switch result {
                    case .upToDate:
                        Text("You're up to date!")
                            .font(.title3.weight(.semibold))
                        Text("Emebal \(current) is the newest version.")
                            .foregroundStyle(.secondary)
                    case .failed:
                        Text("Couldn't check for updates")
                            .font(.title3.weight(.semibold))
                        Text("GitHub couldn't be reached. Check your connection and try again.")
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                CloseButton { UpdateChecker.shared.closeWindow() }
            }
            HStack {
                Spacer()
                Button("OK") { UpdateChecker.shared.closeWindow() }
                    .buttonStyle(ClayButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding([.horizontal, .bottom], 16)
        .padding(.top, 12 - titlebarHeight)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A release's notes as GitHub shows them, from the changelog's Markdown:
/// "### Added" titles and "- " items, whose lines continue indented. The
/// install instructions at the end are left out: the window says how to
/// update.
struct ReleaseNotes: View {
    let markdown: String

    enum Block: Equatable {
        case title(String)
        case item(String)
        case paragraph(String)
    }

    static func blocks(of markdown: String) -> [Block] {
        var blocks: [Block] = []
        var current: Block?
        func flush() {
            if let current { blocks.append(current) }
            current = nil
        }
        for line in markdown.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("### ") {
                flush()
                let title = String(trimmed.dropFirst(4))
                if title == "Install" { break }
                blocks.append(.title(title))
            } else if trimmed.hasPrefix("- ") {
                flush()
                current = .item(String(trimmed.dropFirst(2)))
            } else if trimmed.isEmpty {
                flush()
            } else {
                switch current {
                case .item(let text): current = .item(text + " " + trimmed)
                case .paragraph(let text): current = .paragraph(text + " " + trimmed)
                default: current = .paragraph(trimmed)
                }
            }
        }
        flush()
        return blocks
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(Self.blocks(of: markdown).enumerated()), id: \.offset) { index, block in
                switch block {
                case .title(let text):
                    Text(text)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, index == 0 ? 0 : 6)
                case .item(let text):
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(verbatim: "•")
                            .foregroundStyle(.secondary)
                        Text(Self.inline(text))
                    }
                case .paragraph(let text):
                    Text(Self.inline(text))
                }
            }
        }
        .textSelection(.enabled)
    }

    /// Bold, code and links, as in the notes.
    private static func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}
