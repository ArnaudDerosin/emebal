import CoreGraphics
import Testing
@testable import Emebal

struct ScreenTextTests {
    private func line(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat = 200, height: CGFloat = 30) -> TextLine {
        TextLine(text: text, rect: CGRect(x: x, y: y, width: width, height: height))
    }

    @Test func joinsWrappedLinesOfACell() {
        let blocks = ScreenText.blocks(from: [
            line("1枠で全シーンをカバ", x: 1280, y: 123),
            line("ー。他社も音声で直", x: 1282, y: 171),
            line("実装済み", x: 993, y: 125, width: 120),
        ])
        #expect(blocks.map(\.text).sorted() == ["1枠で全シーンをカバー。他社も音声で直", "実装済み"])
    }

    @Test func separatesRowsAfterABiggerGap() {
        let blocks = ScreenText.blocks(from: [
            line("ーンで補っている", x: 1280, y: 270),
            line("実行前に Face ID", x: 1282, y: 350),
        ])
        #expect(blocks.count == 2)
    }

    @Test func separatesTextOfAnotherSize() {
        let blocks = ScreenText.blocks(from: [
            line("Title", x: 0, y: 0, height: 60),
            line("Body text", x: 0, y: 70, height: 30),
        ])
        #expect(blocks.count == 2)
    }

    @Test func joinsWithOrWithoutASpace() {
        #expect(ScreenText.join("Nature Lock を", "解錠") == "Nature Lock を解錠")
        #expect(ScreenText.join("Alexa / Google", "HomeLink") == "Alexa / Google HomeLink")
        #expect(ScreenText.join("well-", "known") == "well-known")
    }

    @Test func skipsBlocksWithoutWords() {
        #expect(!ScreenText.hasWords("#"))
        #expect(!ScreenText.hasWords("4"))
        #expect(ScreenText.hasWords("新規"))
    }

    @Test func roomReachesTheNextColumnAndRow() {
        let cell = CGRect(x: 340, y: 1034, width: 150, height: 30)
        let rects = [cell, CGRect(x: 645, y: 1034, width: 280, height: 30), CGRect(x: 340, y: 1165, width: 250, height: 30)]
        let room = ScreenTranslationModel.room(for: cell, among: rects, in: CGSize(width: 1640, height: 1576))
        #expect(abs(room.maxX - 630) < 0.001)
        #expect(abs(room.maxY - 1157.5) < 0.001)
    }
}
