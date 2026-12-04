import Testing
@testable import Emebal

@Suite("Romaji")
struct RomajiTests {
    @Test("Reads Japanese the way Google Translate shows it", arguments: [
        ("東京に行きたいです。", "Tōkyō ni ikitai desu."),
        ("私は学校へ行きます", "Watashi wa gakkō e ikimasu"),
        ("ケーキを作って", "Kēki o tsukutte"),
        ("食べられなかった。", "Taberarenakatta."),
        ("ちょっと待って", "Chotto matte"),
        ("本を読んで、お金がない！", "Hon o yonde, okane ga nai!"),
        ("「こんにちは」と言った", "\"Kon'nichiwa\" to itta"),
        ("思う", "Omou"),
        ("iOS 26以降", "iOS 26 ikō"),
        ("二回呼ばれた", "Nikai yobareta"),
        ("三回目", "Sankaime"),
        ("42行目", "42 gyōme"),
        ("大きな目", "Ōkina me"),
        ("追加した方がいい", "Tsuika shita hō ga ii"),
        ("勉強しない", "Benkyō shinai"),
        ("安いので買った", "Yasui node katta"),
        ("学校の電話で話す", "Gakkō no denwa de hanasu"),
        ("リトライ処理を入れる", "Ritorai shori o ireru"),
        ("考慮されていないようです", "Kōryo sarete inai yō desu"),
        ("まだ来ていない", "Mada kite inai"),
    ])
    func readings(text: String, expected: String) {
        #expect(Romaji.of(text) == expected)
    }

    @Test("Leaves code and English as written, and keeps line breaks")
    func mixed() {
        #expect(Romaji.of("このPRで`sendEvent()`を修正しました\n明日") == "Kono PR de `sendEvent()` o shūsei shimashita\nAsu")
    }

    @Test("Code at the start of a sentence, and file names, keep their case")
    func codeKeepsItsCase() {
        #expect(Romaji.of("sendDisconnectionEventが二回呼ばれているので、src/ble/session.tsの42行目で早期リターンを追加した方がいいと思います。")
            == "sendDisconnectionEvent ga nikai yobarete iru node, src/ble/session.ts no 42 gyōme de sōki ritān o tsuika shita hō ga ii to omoimasu.")
        #expect(Romaji.of("README.mdを更新。next.jsも") == "README.md o kōshin. next.js mo")
    }

    @Test("Nothing for text without Japanese")
    func notJapanese() {
        #expect(Romaji.of("Hello, world") == nil)
    }
}
