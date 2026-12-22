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

    @Test func keepsListItemsApart() {
        let blocks = ScreenText.blocks(from: [
            line("・デモの家の場面で、カーテンも動かす", x: 56, y: 135, height: 36),
            line("・ REAL_ACTIONS", x: 56, y: 196, height: 31),
            line("Continued on a second line", x: 90, y: 230, height: 31),
        ])
        #expect(blocks.map(\.text) == ["デモの家の場面で、カーテンも動かす", "REAL_ACTIONS Continued on a second line"])
        #expect(blocks.map(\.marker) == ["・", "・"])
    }

    @Test func putsLoneBulletsBackBeforeTheirText() {
        let blocks = ScreenText.blocks(from: [
            line("V2はルールを作り直しました。確", x: 84, y: 78, width: 950, height: 29),
            line("•", x: 55, y: 78, width: 9, height: 29),
            line("かめられないまま合格です。", x: 79, y: 106, width: 500, height: 29),
            line("操作前のトレンドを差し引く。", x: 127, y: 149, width: 860, height: 27),
            line("•", x: 97, y: 149, width: 10, height: 27),
            line("。 暖房の窓を30分にする。", x: 91, y: 190, width: 280, height: 27),
        ])
        #expect(blocks.map(\.text) == ["V2はルールを作り直しました。確かめられないまま合格です。", "操作前のトレンドを差し引く。", "暖房の窓を30分にする。"])
        #expect(blocks.map(\.marker) == ["•", "•", "。"])
    }

    @Test func putsTheEndOfALineBack() {
        let blocks = ScreenText.blocks(from: [
            line("てくる DRY は、あわせて、EndpointHealth", x: 106, y: 224, width: 891, height: 28),
            line("を", x: 1006, y: 224, width: 18, height: 28),
            line("3.2", x: 1034, y: 224, width: 33, height: 28),
        ])
        #expect(blocks.map(\.text) == ["てくる DRY は、あわせて、EndpointHealthを3.2"])
    }

    @Test func keepsIconsThroughTheTranslation() {
        let text = "Lambda: \u{FFFC} エアコンを合わせる・\u{FFFC} 照明を合わせる"
        #expect(ScreenText.numberingIcons(text) == "Lambda: ⟦1⟧ エアコンを合わせる・⟦2⟧ 照明を合わせる")
        let translation = "Lambda: ⟦1⟧ Align the AC · ⟦2⟧ Align the lights"
        #expect(ScreenText.pieces(of: translation, icons: 2) == [
            .text("Lambda: "), .icon(0), .text(" Align the AC · "), .icon(1), .text(" Align the lights"),
        ])
        // A missing or repeated icon: shown without icons.
        #expect(ScreenText.pieces(of: "Lambda: ⟦1⟧ Align the AC", icons: 2) == nil)
        #expect(ScreenText.pieces(of: "⟦1⟧ A ⟦1⟧ B", icons: 2) == nil)
        #expect(ScreenText.withoutIcons("Lambda: ⟦1⟧ Align the AC · ⟦2") == "Lambda: Align the AC ·")
        #expect(ClaudeTranslator.screenPrompt(for: ["⟦1⟧ 照明"], into: TargetLanguage(id: "en")).contains("stand for icons"))
        #expect(!ClaudeTranslator.screenPrompt(for: ["照明"], into: TargetLanguage(id: "en")).contains("stand for icons"))
    }

    @Test func findsListMarkers() {
        func marker(_ text: String) -> String? { ScreenText.listMarker(in: text)?.marker }
        #expect(marker("• Item") == "•")
        #expect(marker("・項目") == "・")
        #expect(marker("- Item") == "-")
        #expect(marker("1. First") == "1.")
        #expect(marker("(2) Second") == "(2)")
        #expect(marker("③ 三つ目") == "③")
        #expect(marker("*開発者はJSTで開発している") == "*")
        #expect(marker("＊一部のテスト") == "＊")
        #expect(marker("*CIは CIの環境で") == "*")
        #expect(marker("*Note*: read this") == nil)
        #expect(marker("-5 degrees") == nil)
        #expect(marker("2024. A year") == nil)
        #expect(marker("1.5 kg") == nil)
        #expect(marker("2．定期の温度報告") == "2．")
        #expect(marker("3.電源 OFF") == "3.")
        #expect(marker("3.2を必須に") == nil)
        #expect(marker("Item") == nil)
        #expect(marker("・") == nil)
        #expect(ScreenText.shownMarker("・") == "•")
        #expect(ScreenText.shownMarker("-") == "•")
        #expect(ScreenText.shownMarker("。") == "◦")
        #expect(ScreenText.shownMarker("▶") == "▶")
        #expect(ScreenText.shownMarker("1.") == "1.")
        #expect(ScreenText.shownMarker("③") == "③")
    }

    @Test func leavesCodeAloneUntranslated() {
        #expect(ScreenText.isOnlyCode("`8bd26da`"))
        #expect(ScreenText.isOnlyCode("`spec/` / `docs/`"))
        #expect(!ScreenText.isOnlyCode("`8bd26da10a` で直しました"))
        #expect(!ScreenText.isOnlyCode("8bd26da"))
    }

    @Test func keepsAColoredRunOverTwoLines() {
        #expect(ScreenText.join("PR （⟨alexa-⟩", "⟨event-service⟩）") == "PR （⟨alexa-event-service⟩）")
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

    /// A dark page with boxes of other colors, each with white ink inside.
    private func boxes(_ boxes: [(Range<Int>, gray: CGFloat)], width: Int = 400, height: Int = 40) -> PixelSampler {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(gray: 0.06, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        for (range, gray) in boxes {
            context.setFillColor(gray: gray, alpha: 1)
            context.fill(CGRect(x: range.lowerBound, y: 2, width: range.count, height: height - 4))
            context.setFillColor(gray: 1, alpha: 1)
            for x in stride(from: range.lowerBound + 6, to: range.upperBound - 6, by: 10) {
                context.fill(CGRect(x: x, y: 12, width: 3, height: 16))
            }
        }
        return PixelSampler(context.makeImage()!)!
    }

    @Test func findsInlineCodeOnASubtleBackground() {
        let line = CGRect(x: 20, y: 0, width: 360, height: 40)
        // GitHub's code: a slightly lighter box.
        let code = ScreenText.codeSpans(in: line, sampler: boxes([(100..<220, 0.13)]))
        #expect(code.count == 1)
        #expect(abs((code.first?.rect.minX ?? 0) - 100) <= 1 && abs((code.first?.rect.maxX ?? 0) - 220) <= 1)
        // A solid icon or a colored button is no code.
        #expect(ScreenText.codeSpans(in: line, sampler: boxes([(100..<220, 0.9)])).isEmpty)
        // Nor are a badge's two halves, which touch.
        #expect(ScreenText.codeSpans(in: line, sampler: boxes([(100..<180, 0.15), (180..<260, 0.25)])).isEmpty)
    }

    @Test func findsTextReadTwice() {
        #expect(ScreenText.repeated("renameも見るなら ca4b9b78aa", "ca4b9b78aa（Watch") == 10)
        #expect(ScreenText.repeated("Discover の後ろ", "ろに移す") == 0)
        // With a separator read again before it.
        #expect(ScreenText.repeated("「`spec/`・`docs/` など」に絞るか、", "・ `docs/` など」に絞るか、`ios/`") == 18)
    }

    @Test func readsCodeWithPlainPunctuation() {
        #expect(ScreenText.halfWidth("headerRight： （） =>") == "headerRight: () =>")
        #expect(ScreenText.isSubsequence("() = <A />", of: "() => <A />"))
        #expect(!ScreenText.isSubsequence("Bottom", of: "Botton"))
    }

    @Test func showsCodeAndColorsOnlyBetweenPairedMarks() {
        var paired = ScreenText.StyleState("In `a` and ⟨b⟩", code: true)
        #expect(paired.spans(in: "In `a` and ").map(\.isCode) == [false, true, false])
        #expect(paired.spans(in: "⟨b⟩").map(\.isColored) == [true])
        var unpaired = ScreenText.StyleState("In `a` and `b ⟨c", code: true)
        #expect(unpaired.spans(in: "In `a` and `b ⟨c").map(\.text) == ["In ", "a", " and ", "b ", "c"])
        #expect(!unpaired.spans(in: "x").contains { $0.isCode || $0.isColored })
        // Backticks that were on the screen as text.
        var text = ScreenText.StyleState("`a`", code: false)
        #expect(text.spans(in: "`a`").map(\.text) == ["`a`"])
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

    @Test func keepsCodeOnlyWhenThereIsSome() {
        let target = TargetLanguage(id: "en")
        #expect(ClaudeTranslator.screenPrompt(for: ["`SceneView` の hooks"], into: target).contains("between backticks"))
        #expect(!ClaudeTranslator.screenPrompt(for: ["hooks"], into: target).contains("between backticks"))
    }

    @Test func readsNumberedLines() {
        let answer = "noise\n[1] Created by\n[2] Not started\n[3]   Priority  "
        #expect(ClaudeTranslator.numberedLines(answer) == [1: "Created by", 2: "Not started", 3: "Priority"])
    }

    @Test func leavesOutTheLineStillBeingWritten() {
        #expect(ClaudeTranslator.numberedLines("[1] Created by\n[2] Not sta", isComplete: false) == [1: "Created by"])
        // A piece Claude broke over several lines stays whole.
        #expect(ClaudeTranslator.numberedLines("[1] Prerequisites\n* Developers work in JST.\n[2] Goals") == [1: "Prerequisites * Developers work in JST.", 2: "Goals"])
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

struct ScreenEngineTests {
    @Test func followsThePanelWhenOnlyOneEngineIsOn() {
        #expect(ScreenTranslationModel.engine(isAppleEnabled: false, isClaudeEnabled: true, chosen: .apple) == .claude)
        #expect(ScreenTranslationModel.engine(isAppleEnabled: true, isClaudeEnabled: false, chosen: .claude) == .apple)
        // Both on: the last choice on the toolbar. Both off: none.
        #expect(ScreenTranslationModel.engine(isAppleEnabled: true, isClaudeEnabled: true, chosen: .claude) == .claude)
        #expect(ScreenTranslationModel.engine(isAppleEnabled: false, isClaudeEnabled: false, chosen: .apple) == nil)
    }
}

struct ScreenCommandKeyTests {
    private func position(_ text: String, _ offset: Int) -> Bool {
        ScreenText.isCommandKeyPosition(in: text, at: text.index(text.startIndex, offsetBy: offset))
    }

    @Test func findsWhereVisionPutsSomethingElseForCommand() {
        #expect(position("選んでみCを2回", 3))
        #expect(position("選んでおC", 3))
        // Kana before a word in capitals, or a lowercase letter, stay.
        #expect(!position("のCPU", 0))
        #expect(!position("みc", 0))
        #expect(!position("ABC", 1))
    }

    @Test func checksOnlyEightsOnTheirOwn() {
        func lone(_ text: String, _ offset: Int) -> Bool {
            ScreenText.isLoneEight(in: text, at: text.index(text.startIndex, offsetBy: offset))
        }
        #expect(lone("選び、8を押した", 3))
        #expect(lone("press 8C twice", 6))
        #expect(!lone("1728x1006", 2))
        #expect(!lone("se8-73", 2))
        #expect(!lone("18:14", 1))
        #expect(lone("8 items", 0))
    }

    @Test func findsDigitPairsVisionReadsForCommand() {
        let text = "（86CC）"
        #expect(ScreenText.isDigitPair(in: text, at: text.index(after: text.startIndex)))
        let longer = "1986年"
        #expect(!ScreenText.isDigitPair(in: longer, at: longer.index(longer.startIndex, offsetBy: 2)))
        let time = "23:02"
        #expect(!ScreenText.isDigitPair(in: time, at: time.index(time.startIndex, offsetBy: 3)))
    }

    @Test func commandIsSquareAndSymmetric() {
        // A ring with four loops, like ⌘.
        let size = 9
        let command = (0..<size).map { y in (0..<size).map { x in
            [0, 2, 6, 8].contains(x) && [0, 2, 6, 8].contains(y) || x == 2 || x == 6 || y == 2 || y == 6
        } }
        #expect(ScreenText.isCommandKeyShape(CGRect(x: 0, y: 0, width: 9, height: 9), mask: command))
        // An 8 is half as wide.
        #expect(!ScreenText.isCommandKeyShape(CGRect(x: 0, y: 0, width: 5, height: 9), mask: command))
        // A kana-like stroke isn't symmetric.
        let stroke = (0..<size).map { y in (0..<size).map { x in x == y || (y == 0 && x < 4) } }
        #expect(!ScreenText.isCommandKeyShape(CGRect(x: 0, y: 0, width: 9, height: 9), mask: stroke))
    }
}

struct ScreenTextStyleTests {
    private func line(_ text: String, y: CGFloat, height: CGFloat = 30, color: RGB, bold: Bool = false) -> TextLine {
        TextLine(
            text: text, rect: CGRect(x: 100, y: y, width: 300, height: height),
            style: TextStyle(foreground: color, isBold: bold)
        )
    }

    private let white = RGB(red: 0.92, green: 0.95, blue: 0.99)
    private let blue = RGB(red: 0.67, green: 0.78, blue: 0.92)

    @Test func keepsATitleInAnotherColorApartFromItsText() {
        let blocks = ScreenText.blocks(from: [
            line("集めない", y: 0, height: 34, color: blue, bold: true),
            line("業務に要る項目だけ受", y: 44, color: white),
            line("け取る。", y: 84, color: white),
        ])
        #expect(blocks.map(\.text) == ["集めない", "業務に要る項目だけ受け取る。"])
        #expect(blocks.map(\.isBold) == [true, false])
    }

    @Test func keepsABoldTitleApartFromItsText() {
        let blocks = ScreenText.blocks(from: [
            line("Q3 あなたならどうする？", y: 0, color: white, bold: true),
            line("前の案件の顧客リストが", y: 40, color: white),
        ])
        #expect(blocks.count == 2)
    }

    @Test func joinsLinesThatLookAlike() {
        let blocks = ScreenText.blocks(from: [
            line("使い終わったら消す。", y: 0, color: white),
            line("PC・個人のドライ", y: 40, color: RGB(red: 0.91, green: 0.95, blue: 0.98)),
        ])
        #expect(blocks.map(\.text) == ["使い終わったら消す。PC・個人のドライ"])
    }

    /// Text drawn in white on a dark page, as Vision would box it.
    private func rendered(_ text: String, weight: NSFont.Weight, underline: Bool = false, rule: Bool = false) -> (PixelSampler, CGRect) {
        let width = 900, height = 120
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(red: 0.1, green: 0.14, blue: 0.2, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let font = NSFont.systemFont(ofSize: 48, weight: weight)
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
        if underline { attributes[.underlineStyle] = NSUnderlineStyle.thick.rawValue }
        let string = NSAttributedString(string: text, attributes: attributes)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        string.draw(at: NSPoint(x: 40, y: 30))
        if rule {
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 22, width: width, height: 3))
        }
        NSGraphicsContext.restoreGraphicsState()
        let size = string.size()
        // From the top left, in pixels: the text's line, descenders included.
        let rect = CGRect(x: 40, y: CGFloat(height) - 30 - size.height, width: size.width, height: size.height + 4)
        return (PixelSampler(context.makeImage()!)!, rect)
    }

    @Test func tellsBoldFromRegular() {
        let (regularSampler, regularRect) = rendered("Information you don't have", weight: .regular)
        #expect(!ScreenText.style(of: regularRect, sampler: regularSampler).isBold)
        let (boldSampler, boldRect) = rendered("Information you don't have", weight: .bold)
        #expect(ScreenText.style(of: boldRect, sampler: boldSampler).isBold)
    }

    @Test func findsAnUnderline() {
        let (sampler, rect) = rendered("Sensitive information", weight: .bold, underline: true)
        #expect(ScreenText.style(of: rect, sampler: sampler).isUnderlined)
        let (plainSampler, plainRect) = rendered("Sensitive information", weight: .bold)
        #expect(!ScreenText.style(of: plainRect, sampler: plainSampler).isUnderlined)
    }

    @Test func aRuleAcrossThePageIsNoUnderline() {
        let (sampler, rect) = rendered("Sensitive information", weight: .regular, rule: true)
        #expect(!ScreenText.style(of: rect, sampler: sampler).isUnderlined)
    }

    @Test func measuresStrokes() {
        // Two vertical bars, 3 pixels wide.
        let mask = (0..<20).map { _ in (0..<20).map { x in (2..<5).contains(x) || (10..<13).contains(x) } }
        #expect(ScreenText.strokeWidth(mask) == 3)
    }
}

@Suite("Screen Area Shortcut")
struct ScreenShortcutTests {
    @Test func everyShortcutHasAKeyAndSymbols() {
        for shortcut in ScreenShortcut.allCases where shortcut != .off {
            #expect(shortcut.keyCode != nil)
            #expect(shortcut.carbonModifiers != 0)
            #expect(shortcut.symbols != nil)
        }
        #expect(ScreenShortcut.off.keyCode == nil)
        #expect(ScreenShortcut.off.symbols == nil)
    }
}
