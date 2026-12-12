import Foundation
import Testing
@testable import Emebal

struct TranslateLinkTests {
    @Test func readsText() {
        let url = URL(string: "emebal://translate?text=Bonjour%20le%20monde%0A")!
        #expect(TranslateLink(url: url) == .text("Bonjour le monde"))
    }

    @Test func readsJapaneseAndPlus() {
        let url = URL(string: "emebal://translate?text=%E3%81%93%E3%82%93%E3%81%AB%E3%81%A1%E3%81%AF%2B1")!
        #expect(TranslateLink(url: url) == .text("こんにちは+1"))
    }

    @Test func withoutTextTranslatesClipboard() {
        #expect(TranslateLink(url: URL(string: "emebal://translate")!) == .clipboard)
    }

    @Test func rejectsOtherLinks() {
        #expect(TranslateLink(url: URL(string: "emebal://settings")!) == nil)
        #expect(TranslateLink(url: URL(string: "https://translate?text=a")!) == nil)
        #expect(TranslateLink(url: URL(string: "emebal://translate?text=%20")!) == nil)
    }
}
