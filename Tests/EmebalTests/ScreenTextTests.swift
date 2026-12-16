import AppKit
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

struct ScreenTextGapTests {
    /// A dark row with white "ink" blocks at the given x ranges.
    private func row(_ inks: [Range<Int>], width: Int = 200, height: Int = 20) -> PixelSampler {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(gray: 0.1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(gray: 1, alpha: 1)
        for ink in inks { context.fill(CGRect(x: ink.lowerBound, y: 4, width: ink.count, height: 12)) }
        return PixelSampler(context.makeImage()!)!
    }

    @Test func iconsAndCountsAreDecoration() {
        #expect(ScreenText.isDecoration("◎"))
        #expect(ScreenText.isDecoration("日 2"))
        #expect(ScreenText.isDecoration("日2"))
        // Text, even short.
        #expect(!ScreenText.isDecoration("1"))
        #expect(!ScreenText.isDecoration("を"))
        #expect(!ScreenText.isDecoration("ー"))
        #expect(!ScreenText.isDecoration("新規"))
        #expect(ScreenText.isDecoration("※"))
        // Punctuation in a time isn't an icon.
        #expect(!ScreenText.isDecoration("13:58"))
    }

    @Test func mixedTitlesWithJapaneseNeedTranslating() {
        #expect(ScreenText.hasCJK("Remo4 HW改善"))
        #expect(!ScreenText.hasCJK("Not started"))
    }

    @Test func findsWideGapsButNotSpacesBetweenWords() {
        // A 20-point line: a 12-point gap (an icon after a title) splits,
        // a 5-point space between words doesn't.
        let sampler = row([10..<60, 65..<100, 112..<150])
        let gaps = ScreenText.gaps(in: CGRect(x: 0, y: 0, width: 200, height: 20), sampler: sampler)
        #expect(gaps.map(\.midX) == [106])
    }
}

struct ScreenClaudeTests {
    @Test func numbersEachPieceInReadingOrder() {
        let prompt = ClaudeTranslator.screenPrompt(for: ["起票者", "実装済みの\nテレビ"], into: TargetLanguage(id: "en"))
        #expect(prompt.contains("[1] 起票者\n[2] 実装済みの テレビ"))
        #expect(prompt.contains("into English"))
    }

    @Test func readsNumberedLines() {
        let answer = "[1] Created by\n[2] Not started\nnoise\n[3]   Priority  "
        #expect(ClaudeTranslator.numberedLines(answer) == [1: "Created by", 2: "Not started", 3: "Priority"])
    }

    @Test func leavesOutTheLineStillBeingWritten() {
        #expect(ClaudeTranslator.numberedLines("[1] Created by\n[2] Not sta", isComplete: false) == [1: "Created by"])
    }
}

@MainActor
struct ScreenToolbarTests {
    private let screen = NSRect(x: 0, y: 0, width: 1000, height: 800)
    private let size = CGSize(width: 300, height: 30)

    @Test func goesUnderTheArea() {
        let frame = ScreenTranslator.toolbarFrame(size: size, next: NSRect(x: 100, y: 400, width: 200, height: 40), on: screen)
        #expect(abs(frame.maxY - 392) < 0.5)
        #expect(frame.minX == 100)
    }

    @Test func goesAboveWhenTheAreaIsAtTheBottom() {
        let frame = ScreenTranslator.toolbarFrame(size: size, next: NSRect(x: 100, y: 10, width: 200, height: 40), on: screen)
        #expect(abs(frame.minY - 58) < 0.5)
    }

    @Test func goesInsideWhenTheAreaFillsTheScreen() {
        let frame = ScreenTranslator.toolbarFrame(size: size, next: screen, on: screen)
        #expect(screen.contains(frame))
    }

    @Test func staysOnScreenAtTheRightEdge() {
        let frame = ScreenTranslator.toolbarFrame(size: size, next: NSRect(x: 900, y: 400, width: 100, height: 40), on: screen)
        #expect(frame.maxX <= 1000 - 8)
    }
}

struct ScreenColorTests {
    @Test func coversTextOnADarkButtonWithTheButtonsColor() {
        // A black page, a gray button with 2 points of padding, white text.
        let context = CGContext(data: nil, width: 120, height: 40, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(gray: 0.05, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 120, height: 40))
        context.setFillColor(gray: 0.3, alpha: 1)
        context.fill(CGRect(x: 18, y: 8, width: 84, height: 24))
        context.setFillColor(gray: 1, alpha: 1)
        for x in stride(from: 22, to: 98, by: 8) { context.fill(CGRect(x: x, y: 12, width: 3, height: 16)) }
        let sampler = PixelSampler(context.makeImage()!)!
        let text = CGRect(x: 20, y: 10, width: 80, height: 20)
        #expect(abs(sampler.fill(behind: text).red - 0.3) < 0.03)
        // The ring outside the text falls on the page.
        #expect(sampler.background(around: text).red < 0.1)
    }
}
