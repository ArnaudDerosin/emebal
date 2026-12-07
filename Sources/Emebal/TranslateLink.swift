import Foundation

/// An `emebal://translate?text=…` link, which lets other apps and scripts
/// (an editor, a shell, Shortcuts) show a translation without ⌘C C:
///
///     open "emebal://translate?text=Bonjour%20le%20monde"
///
/// `emebal://translate` without `text` translates the clipboard, like
/// Translate Clipboard in the menu.
enum TranslateLink: Equatable {
    case text(String)
    case clipboard

    init?(url: URL) {
        guard url.scheme?.lowercased() == "emebal",
              url.host()?.lowercased() == "translate",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }
        guard let value = components.queryItems?.first(where: { $0.name == "text" })?.value else {
            self = .clipboard
            return
        }
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        self = .text(text)
    }
}
