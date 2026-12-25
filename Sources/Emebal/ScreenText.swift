import CoreGraphics
import Foundation
import Vision

/// One line of text found in an image, with its rectangle in the image's
/// pixels (origin at the top left).
struct TextLine: Equatable, Sendable {
    var text: String
    var rect: CGRect
    /// The icons in the line (a page icon in Notion), in order: each is a
    /// "\u{FFFC}" in `text`, put back in the translation.
    var icons: [CGRect] = []
    /// The inline code in the line (GitHub's `code`), in order: each is
    /// between backticks in `text`.
    var code: [CodeSpan] = []
    /// The color of the words between "⟨" and "⟩" in `text`, in another
    /// color than the rest (a link).
    var color: RGB? = nil
    /// How the line looks, for its translation to look the same; nil when
    /// unknown.
    var style: TextStyle? = nil
}

/// How a line of text looks: its color, and whether it's bold or underlined.
struct TextStyle: Equatable, Sendable {
    var foreground: RGB
    var isBold = false
    var isUnderlined = false
    /// How tall its letters are, in pixels (see `ScreenText.letterHeight`).
    var letterHeight: Double = 0
    /// The line's height as Vision boxes lines, worked out from its letters,
    /// for the translation's size; nil when unknown.
    var height: CGFloat? = nil

    /// Whether two lines look alike, so they may be one paragraph. A title
    /// right above its text (a card's "集めない", a quiz's "A") is bold or in
    /// another color.
    func matches(_ other: TextStyle) -> Bool {
        isBold == other.isBold && foreground.distance(to: other.foreground) < 0.15
    }
}

/// Inline code: its box, its background, and the page's color around it.
struct CodeSpan: Equatable, Sendable {
    var rect: CGRect
    var background: RGB
    var page: RGB
}

/// Lines that belong together (a paragraph, a table cell), translated as one
/// text so a sentence cut over two lines stays one sentence.
struct TextBlock: Equatable, Sendable {
    var lines: [TextLine]

    /// The bullet or number of a list item ("・", "1."), kept out of the
    /// translation and shown before it.
    var marker: String? {
        lines.first.flatMap { ScreenText.listMarker(in: $0.text) }?.marker
    }

    /// The text to translate, without the list marker.
    var text: String {
        let first = lines.first.map { line in
            ScreenText.listMarker(in: line.text).map { String(line.text[$0.end...]) } ?? line.text
        } ?? ""
        return lines.dropFirst().reduce(first) { joined, line in
            ScreenText.join(joined, line.text)
        }
    }

    /// The rectangles of the icons, in the order of their "\u{FFFC}" in
    /// `text`.
    var icons: [CGRect] { lines.flatMap(\.icons) }

    /// Bold or underlined when most of its lines are.
    var isBold: Bool { lines.filter { $0.style?.isBold == true }.count * 2 > lines.count }
    var isUnderlined: Bool { lines.filter { $0.style?.isUnderlined == true }.count * 2 > lines.count }

    /// Its first inline code, for the colors, if it has any.
    var code: CodeSpan? { lines.lazy.flatMap(\.code).first }

    /// The color of its words between "⟨" and "⟩", if it has any.
    var color: RGB? { lines.lazy.compactMap(\.color).first }

    var rect: CGRect {
        lines.dropFirst().reduce(lines.first?.rect ?? .zero) { $0.union($1.rect) }
    }

    /// The height of one line: the translation is drawn at about this size.
    var lineHeight: CGFloat {
        let heights = lines.map { $0.style?.height ?? $0.rect.height }.sorted()
        return heights.isEmpty ? 0 : heights[heights.count / 2]
    }
}

/// Reads the text in a screenshot, on the Mac, and groups its lines into
/// blocks.
enum ScreenText {
    /// Finds the lines of text in the image. Japanese, Chinese and Korean are
    /// read much better when Vision is told the language, so the image is
    /// read in the first of them in the Mac's languages, if any, or with
    /// automatic detection. When the text turns out to be in another of them,
    /// it's read again in that language.
    static func lines(in image: CGImage, userLanguages: [String] = Locale.preferredLanguages) async throws -> [TextLine] {
        let guess = userLanguages.lazy.map(Locale.Language.init(identifier:)).compactMap(cjkVisionLanguage).first
        var languages = guess.map { [$0, "en-US"] }
        var found = try recognize(image, languages: languages)
        let text = found.map(\.text).joined(separator: "\n")
        if let language = LanguageDetection.detect(text, userLanguages: userLanguages),
           let visionLanguage = cjkVisionLanguage(language),
           visionLanguage != guess {
            languages = [visionLanguage, "en-US"]
            found = try recognize(image, languages: languages)
        }
        // Icons are found by their shape, but Vision misreads them and the
        // text next to them ("E", "日", "照" out of place); it also cuts
        // lines where inline code's background starts. The image is read
        // again with the icons hidden and the code on the page's color, and
        // each goes back by its place.
        let plain = found.map { TextLine(text: $0.text, rect: $0.rect, color: $0.color) }
        guard let sampler = PixelSampler(image) else { return plain }
        // Colors and weights from the image as it is, before any cleaning.
        let styled = { (lines: [TextLine]) in styling(lines, sampler: sampler) }
        let icons = (found.flatMap(\.icons) + iconsBetween(found, sampler: sampler) + emojiBeside(found, sampler: sampler))
            .reduce(into: [CGRect]()) { icons, icon in
                if !icons.contains(where: { $0.intersects(icon) }) { icons.append(icon) }
            }
        let code = found.flatMap(\.code).reduce(into: [CodeSpan]()) { spans, span in
            // The same code, seen from two pieces of a line.
            if !spans.contains(where: { $0.rect.intersects(span.rect) }) { spans.append(span) }
        }
        guard !icons.isEmpty || !code.isEmpty,
              let cleaned = cleaning(image, icons: icons, code: code, sampler: sampler)
        else { return styled(plain) }
        return styled(try recognize(cleaned, languages: languages, icons: icons, code: code))
    }

    /// Each line with how it looks: its color, whether it's bold or
    /// underlined, and its height.
    ///
    /// Vision's rectangles for lines of one size differ by a third (on a
    /// slide, three titles of one size were 95, 85 and 75 pixels tall), and a
    /// translation drawn at that height came out smaller than the others. The
    /// letters' height doesn't change: each line's height is its letters'
    /// times how much taller Vision's rectangles are than the letters,
    /// typically, among the lines of the same script in the image. A line's
    /// height stays within 40% of its rectangle's, in case its letters were
    /// measured wrong.
    static func styling(_ lines: [TextLine], sampler: PixelSampler) -> [TextLine] {
        let styles = lines.map { style(of: $0.rect, text: $0.text, sampler: sampler) }
        func typicalRatio(eastAsian: Bool) -> CGFloat? {
            let ratios = zip(lines, styles)
                .filter { $1.letterHeight >= 8 && isEastAsian($0.text) == eastAsian }
                .map { $0.rect.height / $1.letterHeight }
                .sorted()
            return ratios.isEmpty ? nil : ratios[ratios.count / 2]
        }
        let ratios = [false: typicalRatio(eastAsian: false), true: typicalRatio(eastAsian: true)]
        return zip(lines, styles).map { line, style in
            var line = line
            var style = style
            if style.letterHeight >= 8, let ratio = ratios[isEastAsian(line.text)] ?? nil {
                style.height = min(max(style.letterHeight * ratio, line.rect.height * 0.7), line.rect.height * 1.4)
            }
            line.style = style
            return line
        }
    }

    /// Whether most of the letters are Japanese, Chinese or Korean.
    static func isEastAsian(_ text: String) -> Bool {
        let eastAsian = text.filter { $0.isLetter && isCJK($0) }.count
        return eastAsian > 0 && eastAsian * 2 >= text.filter(\.isLetter).count
    }

    static func style(of rect: CGRect, text: String, sampler: PixelSampler) -> TextStyle {
        let background = sampler.background(around: rect)
        let mask = sampler.inkMask(in: rect, background: background)
        let height = letterHeight(mask)
        // Strokes are compared with the letters' height, not the line's
        // rectangle: Vision's rectangles for lines of the same size differ by
        // a third, and a line with g, p or y reaches lower. Japanese, Chinese
        // and Korean letters fill more of their height than Latin ones, so
        // their strokes are thinner for it. Letters under 14 pixels are too
        // few pixels to tell, and are left regular.
        let bold = height >= 14 && strokeWidth(mask) / height > (isEastAsian(text) ? 0.16 : 0.205)
        return TextStyle(
            foreground: sampler.foreground(in: rect, background: background),
            isBold: bold,
            isUnderlined: isUnderlined(rect, sampler: sampler, background: background),
            letterHeight: height
        )
    }

    /// How tall the letters are, in pixels: from the top of the ink to the
    /// lowest row with much ink, which is the baseline in Latin text (the
    /// tails of g, p and y below it are a few columns), and the bottom in
    /// Japanese. A row of ink across the line (an underline) isn't a letter.
    static func letterHeight(_ mask: [[Bool]]) -> Double {
        guard let width = mask.first?.count, width > 0 else { return 0 }
        let rows = mask.map { row in
            let ink = row.filter { $0 }.count
            return Double(ink) > Double(width) * 0.8 ? 0 : ink
        }
        guard let top = rows.firstIndex(where: { $0 > 0 }), let peak = rows.max() else { return 0 }
        let baseline = rows.lastIndex { Double($0) >= Double(peak) * 0.3 } ?? top
        return Double(baseline - top + 1)
    }

    /// How thick the strokes are, in pixels: for each pixel of ink, the
    /// shorter of its horizontal and vertical runs of ink, averaged over the
    /// middle half of them (a fraction, as a stroke is often 3 or 4 pixels).
    static func strokeWidth(_ mask: [[Bool]]) -> Double {
        guard let width = mask.first?.count, width > 0 else { return 0 }
        let height = mask.count
        var across = Array(repeating: Array(repeating: 0, count: width), count: height)
        var down = across
        for y in 0..<height {
            var x = 0
            while x < width {
                guard mask[y][x] else { x += 1; continue }
                var end = x
                while end < width && mask[y][end] { end += 1 }
                for i in x..<end { across[y][i] = end - x }
                x = end
            }
        }
        for x in 0..<width {
            var y = 0
            while y < height {
                guard mask[y][x] else { y += 1; continue }
                var end = y
                while end < height && mask[end][x] { end += 1 }
                for i in y..<end { down[i][x] = end - y }
                y = end
            }
        }
        var runs: [Int] = []
        for y in 0..<height {
            for x in 0..<width where mask[y][x] { runs.append(min(across[y][x], down[y][x])) }
        }
        guard !runs.isEmpty else { return 0 }
        runs.sort()
        let middle = runs[(runs.count / 4)...(runs.count * 3 / 4)]
        return Double(middle.reduce(0, +)) / Double(middle.count)
    }

    /// Whether a line is underlined: a row of ink under the text, across
    /// nearly all of it and no further (a table's border or a divider goes
    /// on past the text). Not one letter, whose bottom stroke is a line too.
    static func isUnderlined(_ rect: CGRect, sampler: PixelSampler, background: RGB) -> Bool {
        guard rect.width > rect.height * 2 else { return false }
        func coverage(from minX: CGFloat, to maxX: CGFloat, y: Int) -> Double {
            let columns = sampler.inkColumns(in: CGRect(x: minX, y: CGFloat(y), width: maxX - minX, height: 1), background: background)
            return columns.isEmpty ? 0 : Double(columns.filter { $0 }.count) / Double(columns.count)
        }
        let rows = Int(rect.maxY - rect.height * 0.2)...Int(rect.maxY + rect.height * 0.4)
        return rows.contains { y in
            coverage(from: rect.minX, to: rect.maxX, y: y) > 0.9
                && coverage(from: rect.minX - rect.height, to: rect.minX - rect.height * 0.3, y: y) < 0.2
                && coverage(from: rect.maxX + rect.height * 0.3, to: rect.maxX + rect.height, y: y) < 0.2
        }
    }

    private static func cjkVisionLanguage(_ language: Locale.Language) -> String? {
        switch language.languageCode {
        case .japanese: "ja-JP"
        case .korean: "ko-KR"
        case .chinese: language.script == .hanTraditional ? "zh-Hant" : "zh-Hans"
        default: nil
        }
    }

    /// With `icons` and `code`, the image has them hidden: they're put back
    /// in the text by their place. Without, those found are only reported.
    private static func recognize(
        _ image: CGImage, languages: [String]?, icons known: [CGRect]? = nil, code knownCode: [CodeSpan] = []
    ) throws -> [TextLine] {
        let sampler = PixelSampler(image)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        if let languages {
            request.recognitionLanguages = languages
        } else {
            request.automaticallyDetectsLanguage = true
        }
        try VNImageRequestHandler(cgImage: image).perform([request])
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        func pixels(_ box: CGRect) -> CGRect {
            // Vision's rectangles are normalized, with the origin at the bottom left.
            CGRect(x: box.minX * width, y: (1 - box.maxY) * height, width: box.width * width, height: box.height * height)
        }
        let found = (request.results ?? []).flatMap { observation -> [TextLine] in
            guard let candidate = observation.topCandidates(1).first,
                  !candidate.string.trimmingCharacters(in: .whitespaces).isEmpty
            else { return [] }
            let lineRect = pixels(observation.boundingBox)
            guard let sampler else { return [TextLine(text: candidate.string, rect: lineRect)] }
            // `sources` has, for each character of `text`, where it was in
            // Vision's string, for its box.
            let (keysText, keysSources) = commandKeys(in: candidate, line: lineRect, sampler: sampler, pixels: pixels)
            let (iconsText, iconsSources, icons) = if let known {
                placing(known, in: keysText, sources: keysSources, candidate: candidate, line: lineRect, pixels: pixels)
            } else {
                (keysText, keysSources, iconShapes(in: keysText, sources: keysSources, candidate: candidate, line: lineRect, sampler: sampler, pixels: pixels))
            }
            let (codeText, codeSources, code) = if known != nil {
                markingCode(
                    knownCode, in: iconsText, sources: iconsSources, candidate: candidate, line: lineRect,
                    image: image, pixels: pixels
                )
            } else {
                (iconsText, iconsSources, codeSpans(in: lineRect, sampler: sampler))
            }
            let (text, sources, color) = markingColor(
                in: codeText, sources: codeSources, candidate: candidate, line: lineRect, sampler: sampler, pixels: pixels
            )
            let gapRanges = ScreenText.gaps(in: lineRect, sampler: sampler)
            let gaps = gapRanges.map(\.midX)
            guard !gaps.isEmpty else { return [TextLine(text: text, rect: lineRect, icons: icons, code: code, color: color)] }
            // Each character goes to the part between two gaps that its
            // center falls in; a segment can span several parts.
            var segments: [(range: Range<String.Index>, firstPart: Int, lastPart: Int)] = []
            for (index, source) in zip(text.indices, sources) where !text[index].isWhitespace {
                let range = index..<text.index(after: index)
                guard let box = try? candidate.boundingBox(for: source)?.boundingBox else { continue }
                let part = gaps.filter { $0 < pixels(box).midX }.count
                guard let current = segments.last else {
                    segments.append((range, part, part))
                    continue
                }
                // Full-width punctuation has blank space inside its glyph
                // (。 and 」 on the right, 「 on the left): that's not a gap.
                let previous = text[current.range].last
                let isPunctuationSpace = previous.map(closingPunctuation.contains) == true
                    || openingPunctuation.contains(text[index])
                if part == current.lastPart || isPunctuationSpace {
                    segments[segments.count - 1].range = current.range.lowerBound..<range.upperBound
                    segments[segments.count - 1].lastPart = max(current.lastPart, part)
                } else {
                    segments.append((range, part, part))
                }
            }
            // Only an icon or a count at either end is cut off ("◎ Title",
            // "Title 💬 2"): a gap in the middle, or before real words or a
            // plain number ("1 枠で…"), is just wide spacing.
            func joined(_ first: Int, _ last: Int) -> Substring {
                text[segments[first].range.lowerBound..<segments[last].range.upperBound]
            }
            let last = segments.count - 1
            // The most pieces at each end that together look like decoration.
            let bounds = [lineRect.minX] + gaps + [lineRect.maxX]
            // An icon read as one Latin letter or digit ("O" for "◎", "7"
            // for "↗"): its ink is about square, unlike real letters and
            // digits, and it's followed (or preceded) by a gap much wider
            // than a space.
            func isIcon(_ index: Int) -> Bool {
                let visible = text[segments[index].range].filter { !$0.isWhitespace }
                guard visible.count == 1, let character = visible.first,
                      character.isASCII, character.isLetter || character.isNumber
                else { return false }
                let gapIndex = index == 0 ? segments[index].lastPart : segments[index].firstPart - 1
                guard gapRanges.indices.contains(gapIndex),
                      gapRanges[gapIndex].width > lineRect.height * 0.6
                else { return false }
                let ink = ScreenText.inkRect(
                    from: bounds[segments[index].firstPart], to: bounds[segments[index].lastPart + 1],
                    in: lineRect, sampler: sampler
                )
                let ratio = ink.width / max(ink.height, 1)
                return ratio > 0.75 && ratio < 1.33 && ink.height > lineRect.height * 0.4
            }
            func decoration(_ first: Int, _ last: Int) -> Bool {
                isDecoration(joined(first, last)) || (first == last && isIcon(first))
            }
            let start = (0..<last).last { decoration(0, $0) }.map { $0 + 1 } ?? 0
            let end = ((start + 1)...max(start + 1, last)).first { $0 <= last && decoration($0, last) }.map { $0 - 1 } ?? last
            guard start > 0 || end < segments.count - 1 else { return [TextLine(text: text, rect: lineRect, icons: icons, code: code, color: color)] }
            func line(_ range: Range<String.Index>, parts: ClosedRange<Int>) -> TextLine {
                let ink = ScreenText.inkBounds(from: bounds[parts.lowerBound], to: bounds[parts.upperBound + 1], in: lineRect, sampler: sampler)
                let inside = icons.filter { $0.midX >= bounds[parts.lowerBound] && $0.midX <= bounds[parts.upperBound + 1] }
                let codeInside = code.filter { $0.rect.midX >= bounds[parts.lowerBound] && $0.rect.midX <= bounds[parts.upperBound + 1] }
                let piece = String(text[range])
                return TextLine(text: piece, rect: ink, icons: inside, code: codeInside, color: piece.contains("⟨") ? color : nil)
            }
            let main = line(
                segments[start].range.lowerBound..<segments[end].range.upperBound,
                parts: segments[start].firstPart...segments[end].lastPart
            )
            let edges = (Array(0..<start) + Array((end + 1)..<segments.count)).map { index in
                line(segments[index].range, parts: segments[index].firstPart...segments[index].lastPart)
            }
            return [main] + edges
        }
        return known.map { attaching($0, to: found) } ?? found
    }

    /// Stands for an icon in a line's text.
    static let icon: Character = "\u{FFFC}"

    /// A piece of a translation: text, or an icon by its index.
    enum Piece: Equatable {
        case text(String)
        case icon(Int)
    }

    /// The text with each icon as "⟦1⟧", "⟦2⟧"…, which a translation keeps.
    static func numberingIcons(_ text: String) -> String {
        var number = 0
        return text.reduce(into: "") { result, character in
            guard character == icon else { return result.append(character) }
            number += 1
            result += "⟦\(number)⟧"
        }
    }

    /// The translation cut at its icons, when it kept each of the `count`
    /// icons exactly once; nil otherwise.
    static func pieces(of translation: String, icons count: Int) -> [Piece]? {
        var pieces: [Piece] = []
        var seen: Set<Int> = []
        var rest = Substring(translation)
        while let match = rest.firstMatch(of: #/⟦([0-9]+)⟧/#) {
            let before = String(rest[..<match.range.lowerBound])
            if !before.isEmpty { pieces.append(.text(before)) }
            guard let number = Int(match.output.1), (1...count).contains(number), seen.insert(number).inserted else { return nil }
            pieces.append(.icon(number - 1))
            rest = rest[match.range.upperBound...]
        }
        if !rest.isEmpty { pieces.append(.text(String(rest))) }
        return seen.count == count ? pieces : nil
    }

    /// Which parts of a translation are inline code (between backticks) or
    /// in another color (between "⟨" and "⟩"), piece after piece. Marks
    /// without their pair (a translation still being written, or one that
    /// lost one) style nothing and are only left out. Without `code`,
    /// backticks are text.
    struct StyleState {
        private let hasCode: Bool
        private let isCodePaired: Bool
        private let isColorPaired: Bool
        private var isInCode = false
        private var isInColor = false

        init(_ translation: String, code: Bool) {
            hasCode = code
            isCodePaired = translation.filter { $0 == "`" }.count.isMultiple(of: 2)
            isColorPaired = translation.filter { $0 == "⟨" }.count == translation.filter { $0 == "⟩" }.count
        }

        mutating func spans(in piece: String) -> [(text: String, isCode: Bool, isColored: Bool)] {
            var spans: [(text: String, isCode: Bool, isColored: Bool)] = []
            var current = ""
            func close() {
                if !current.isEmpty { spans.append((current, isCodePaired && isInCode, isColorPaired && isInColor)) }
                current = ""
            }
            for character in piece {
                switch character {
                case "`" where hasCode:
                    close()
                    isInCode.toggle()
                case "⟨":
                    close()
                    isInColor = true
                case "⟩":
                    close()
                    isInColor = false
                default:
                    current.append(character)
                }
            }
            close()
            return spans
        }
    }

    /// The translation without its icons, and without the start of one still
    /// being written ("⟦1").
    static func withoutIcons(_ text: String) -> String {
        text.replacing(#/\s*⟦[0-9]*(⟧|$)/#, with: "")
            .replacingOccurrences(of: String(icon), with: "")
            .trimmingCharacters(in: .whitespaces)
    }

    /// Whether some ink looks like an icon rather than a character: about
    /// square, and as tall as the whole line, where characters (Japanese
    /// ones included) only fill about three quarters of it.
    static func isIcon(_ ink: CGRect, line: CGRect, textHeight: CGFloat) -> Bool {
        let ratio = ink.width / max(ink.height, 1)
        return ratio > 0.75 && ratio < 1.3
            && ink.height >= line.height * 0.85
            && ink.height >= textHeight * 1.2
    }

    /// The runs of ink in a line, split where there's a gap, each with its
    /// ink rectangle: about one per character in Japanese, one per word in
    /// English.
    static func inkClusters(in line: CGRect, sampler: PixelSampler) -> [CGRect] {
        let ink = sampler.inkColumns(in: line, background: sampler.background(around: line))
        let minGap = max(2, Int(line.height * 0.12))
        var clusters: [CGRect] = []
        var start: Int?
        var lastInk = -minGap - 1
        func close() {
            guard let start else { return }
            clusters.append(inkRect(from: line.minX + CGFloat(start), to: line.minX + CGFloat(lastInk + 1), in: line, sampler: sampler))
        }
        for (x, hasInk) in ink.enumerated() where hasInk {
            if start != nil, x - lastInk - 1 >= minGap {
                close()
                start = x
            } else if start == nil {
                start = x
            }
            lastInk = x
        }
        close()
        return clusters
    }

    /// The icons inside a line (Notion's page icon before a link), found by
    /// their shape. Vision reads one as a letter or two ("E", "En", "ビ") or
    /// skips it.
    private static func iconShapes(
        in text: String, sources: [Range<String.Index>], candidate: VNRecognizedText,
        line: CGRect, sampler: PixelSampler, pixels: (CGRect) -> CGRect
    ) -> [CGRect] {
        let emoji = emojiShapes(in: line, sampler: sampler)
        let clusters = inkClusters(in: line, sampler: sampler)
        guard clusters.count > 1 else { return emoji }
        let heights = clusters.map(\.height).sorted()
        let textHeight = heights[heights.count / 2]
        // An icon has a space on each side; letters inside a word ("ig" in
        // "Original", as tall as the line with the dot and the tail) don't.
        let space = line.height * 0.2
        let shapes = clusters.indices.filter { index in
            let cluster = clusters[index]
            let before = index == 0 || cluster.minX - clusters[index - 1].maxX >= space
            let after = index == clusters.count - 1 || clusters[index + 1].minX - cluster.maxX >= space
            return (before && after && isIcon(cluster, line: line, textHeight: textHeight))
                || isEmoji(cluster, textHeight: textHeight, sampler: sampler)
        }.map { clusters[$0] }
        guard !shapes.isEmpty else { return emoji }
        let read = zip(text, sources).compactMap { character, source -> (Character, CGRect)? in
            guard let box = (try? candidate.boundingBox(for: source)?.boundingBox).map(pixels), box.width > 0 else { return nil }
            return (character, box)
        }
        // Vision reads an icon as one letter ("E", "ビ"), or a capital and a
        // small one ("En"); a word or a digit there ("of", "4" cut at a
        // window's edge) is text.
        return shapes.filter { shape in
            let over = read.filter { _, box in
                min(box.maxX, shape.maxX + 2) - max(box.minX, shape.minX - 2) > box.width * 0.5
            }.map(\.0)
            let letters = over.filter { $0.isASCII && $0.isLetter }
            let isLikeIcon = letters.count <= 1
                || (letters.count == 2 && letters[0].isUppercase && letters[1].isLowercase)
            return (isLikeIcon && !over.contains(where: \.isNumber)) || isEmoji(shape, textHeight: textHeight, sampler: sampler)
        }.filter { shape in !emoji.contains { $0.intersects(shape) } } + emoji
    }

    /// The emoji in a line, found by their vivid colors: they may touch the
    /// text, with no gap to tell them apart by.
    static func emojiShapes(in line: CGRect, sampler: PixelSampler) -> [CGRect] {
        // A bit past the line: Vision's may end in the middle of one.
        let area = line.insetBy(dx: -line.height * 0.5, dy: 0)
        let vivid = sampler.vividColumns(in: area, background: sampler.background(around: line))
        var runs: [ClosedRange<Int>] = []
        for (index, isVivid) in vivid.enumerated() where isVivid {
            if let last = runs.last, index - last.upperBound <= 3 {
                runs[runs.count - 1] = last.lowerBound...index
            } else {
                runs.append(index...index)
            }
        }
        return runs.compactMap { run in
            let width = CGFloat(run.count)
            guard width > line.height * 0.5, width < line.height * 1.5 else { return nil }
            let ink = inkRect(from: area.minX + CGFloat(run.lowerBound), to: area.minX + CGFloat(run.upperBound + 1), in: line, sampler: sampler)
            return isEmoji(ink, textHeight: line.height * 0.7, sampler: sampler) ? ink : nil
        }
    }

    /// An emoji: about square, about as tall as the text, in several colors.
    /// Vision doesn't read them, and they may touch the text.
    static func isEmoji(_ ink: CGRect, textHeight: CGFloat, sampler: PixelSampler) -> Bool {
        let ratio = ink.width / max(ink.height, 1)
        return ratio > 0.75 && ratio < 1.3 && ink.height >= textHeight * 0.8
            && sampler.isColorful(ink, background: sampler.background(around: ink))
    }

    /// Emoji right before or after a line, which Vision leaves out of it.
    static func emojiBeside(_ lines: [TextLine], sampler: PixelSampler) -> [CGRect] {
        lines.flatMap { line -> [CGRect] in
            let height = line.rect.height
            let sides = [
                CGRect(x: line.rect.maxX, y: line.rect.minY, width: height * 1.8, height: height),
                CGRect(x: line.rect.minX - height * 1.8, y: line.rect.minY, width: height * 1.8, height: height),
            ]
            return sides.enumerated().compactMap { side, area in
                let clusters = inkClusters(in: area, sampler: sampler)
                // The one nearest the line.
                guard let nearest = side == 0 ? clusters.first : clusters.last else { return nil }
                let gap = side == 0 ? nearest.minX - line.rect.maxX : line.rect.minX - nearest.maxX
                return gap < height * 0.6 && isEmoji(nearest, textHeight: height * 0.7, sampler: sampler) ? nearest : nil
            }
        }
    }

    /// Icons between two pieces Vision read apart on one row ("…にする・",
    /// icon, "EndpointHealth の版"): the only ink in the gap, blank on both
    /// sides, unlike the edge of a button.
    static func iconsBetween(_ lines: [TextLine], sampler: PixelSampler) -> [CGRect] {
        lines.flatMap { row in
            lines.compactMap { line -> CGRect? in
                let overlap = min(row.rect.maxY, line.rect.maxY) - max(row.rect.minY, line.rect.minY)
                let height = max(row.rect.height, line.rect.height)
                let gap = line.rect.minX - row.rect.maxX
                guard overlap > min(row.rect.height, line.rect.height) * 0.5, gap > height * 0.5, gap < height * 3 else { return nil }
                let between = CGRect(x: row.rect.maxX, y: min(row.rect.minY, line.rect.minY), width: gap, height: height)
                let clusters = inkClusters(in: between, sampler: sampler)
                guard clusters.count == 1, isIcon(clusters[0], line: between, textHeight: height * 0.75),
                      clusters[0].minX > between.minX + 2, clusters[0].maxX < between.maxX - 2
                else { return nil }
                return clusters[0]
            }
        }
    }

    /// The image with the icons painted over in their background's color.
    /// The image with the icons covered in their background, and inline
    /// code's background turned to the page's color around it.
    static func cleaning(_ image: CGImage, icons: [CGRect], code: [CodeSpan], sampler: PixelSampler) -> CGImage? {
        let width = image.width, height = image.height
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            // In the image's own colors: Vision reads the rest as it was.
            space: image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        for rect in icons {
            let background = sampler.background(around: rect)
            context.setFillColor(red: background.red, green: background.green, blue: background.blue, alpha: 1)
            let cover = rect.insetBy(dx: -2, dy: -2)
            // CGContext's origin is at the bottom left.
            context.fill(CGRect(x: cover.minX, y: CGFloat(height) - cover.maxY, width: cover.width, height: cover.height))
        }
        guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return context.makeImage() }
        func pixel(_ x: Int, _ y: Int) -> RGB {
            // The bitmap's rows start at the top.
            let offset = (min(max(y, 0), height - 1) * width + min(max(x, 0), width - 1)) * 4
            return RGB(red: Double(data[offset]) / 255, green: Double(data[offset + 1]) / 255, blue: Double(data[offset + 2]) / 255)
        }
        func median(_ pixels: [RGB]) -> RGB {
            func middle(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }
            return RGB(red: middle(pixels.map(\.red)), green: middle(pixels.map(\.green)), blue: middle(pixels.map(\.blue)))
        }
        for span in code {
            // The background goes a bit above and below the text, and its
            // edges blend into the page. Its colors are taken again here, in
            // the image's own color space.
            let area = span.rect.insetBy(dx: -3, dy: -span.rect.height * 0.4)
            let columns = Int(span.rect.minX) + 2..<max(Int(span.rect.minX) + 3, Int(span.rect.minX + span.rect.height * 0.2))
            let background = median(columns.flatMap { x in
                stride(from: Int(span.rect.minY), to: Int(span.rect.maxY), by: 2).map { pixel(x, $0) }
            })
            let page = median(stride(from: Int(area.minX), to: Int(area.maxX), by: 3).flatMap { x in
                [pixel(x, Int(area.minY) - 3), pixel(x, Int(area.maxY) + 3)]
            })
            let reach = background.distance(to: page) + 0.03
            for y in max(0, Int(area.minY))..<min(height, Int(area.maxY)) {
                for x in max(0, Int(area.minX))..<min(width, Int(area.maxX)) {
                    let current = pixel(x, y)
                    guard current.distance(to: background) + current.distance(to: page) < reach else { continue }
                    let offset = (y * width + x) * 4
                    data[offset] = UInt8((page.red * 255).rounded())
                    data[offset + 1] = UInt8((page.green * 255).rounded())
                    data[offset + 2] = UInt8((page.blue * 255).rounded())
                }
            }
        }
        return context.makeImage()
    }

    /// Puts the icons inside a line back in its text, before the first
    /// character after each.
    private static func placing(
        _ known: [CGRect], in text: String, sources: [Range<String.Index>], candidate: VNRecognizedText,
        line: CGRect, pixels: (CGRect) -> CGRect
    ) -> (String, [Range<String.Index>], [CGRect]) {
        let inside = known.filter { rect in
            let overlap = min(rect.maxY, line.maxY) - max(rect.minY, line.minY)
            return overlap > min(rect.height, line.height) * 0.5 && rect.midX > line.minX && rect.midX < line.maxX
        }.sorted { $0.minX < $1.minX }
        guard !inside.isEmpty, let last = sources.last else { return (text, sources, []) }
        var result = ""
        var resultSources: [Range<String.Index>] = []
        var next = 0
        for (character, source) in zip(text, sources) {
            let box = (try? candidate.boundingBox(for: source)?.boundingBox).map(pixels)
            while next < inside.count, let box, box.midX > inside[next].midX {
                result.append(icon)
                resultSources.append(source)
                next += 1
            }
            result.append(character)
            resultSources.append(source)
        }
        for _ in next..<inside.count {
            result.append(icon)
            resultSources.append(last)
        }
        return (result, resultSources, inside)
    }

    /// Puts the words in another color than the rest of the line (a link,
    /// a name) between "⟨" and "⟩", to keep their color in the translation.
    private static func markingColor(
        in text: String, sources: [Range<String.Index>], candidate: VNRecognizedText, line: CGRect,
        sampler: PixelSampler, pixels: (CGRect) -> CGRect
    ) -> (String, [Range<String.Index>], RGB?) {
        guard sources.count == text.count, !text.contains("⟨") else { return (text, sources, nil) }
        let background = sampler.background(around: line)
        let characters = Array(text)
        var isInCode = false
        // Letters and digits only: punctuation is too thin to tell.
        let colors: [RGB?] = characters.indices.map { index in
            let character = characters[index]
            if character == "`" { isInCode.toggle() }
            guard !isInCode, character.isLetter || character.isNumber,
                  let box = (try? candidate.boundingBox(for: sources[index])?.boundingBox).map(pixels), box.width > 1
            else { return nil }
            return sampler.foreground(in: box, background: background)
        }
        // The color the translation is drawn in: the strongest one.
        let main = sampler.foreground(in: line, background: background)
        // A Latin word goes by most of its letters: Vision's box for each
        // letter is only an estimate ("na" of "nature-server").
        var colored = colors.map { $0.map { $0.distance(to: main) > 0.25 } }
        var start = 0
        while start < characters.count {
            var end = start
            if isWordCharacter(characters[start]) {
                while end + 1 < characters.count, isWordCharacter(characters[end + 1]) { end += 1 }
                let measured = (start...end).compactMap { colored[$0] }
                let isWordColored = !measured.isEmpty && Double(measured.filter { $0 }.count) / Double(measured.count) >= 0.6
                for index in start...end where colored[index] != nil || !isWordColored {
                    colored[index] = isWordColored ? true : (colored[index] == nil ? nil : false)
                }
                if isWordColored {
                    // Not the punctuation after it ("undefined,").
                    var wordEnd = end
                    while wordEnd > start, ",.;:!?".contains(characters[wordEnd]) { wordEnd -= 1 }
                    for index in start...wordEnd { colored[index] = true }
                    for index in (wordEnd + 1)..<(end + 1) { colored[index] = nil }
                }
            }
            start = end + 1
        }
        func isColored(_ index: Int) -> Bool { colored[index] ?? false }
        var runs: [ClosedRange<Int>] = []
        var index = 0
        while index < characters.count {
            guard isColored(index) else {
                index += 1
                continue
            }
            var end = index
            var next = index + 1
            // Through spaces and punctuation, up to a letter in the main color.
            while next < characters.count, colored[next] == nil || isColored(next), characters[next] != "`" {
                if isColored(next) { end = next }
                next += 1
            }
            // With the closing bracket of one it opened ("（Detected）").
            let opened = characters[index...end].filter { "(（".contains($0) }.count
            let closed = characters[index...end].filter { ")）".contains($0) }.count
            if opened > closed, end + 1 < characters.count, ")）".contains(characters[end + 1]) { end += 1 }
            if (index...end).filter(isColored).count >= 2 { runs.append(index...end) }
            index = end + 1
        }
        func colorOf(_ run: ClosedRange<Int>) -> RGB? { run.lazy.compactMap { colors[$0] }.first { $0.distance(to: main) > 0.25 } }
        guard let first = runs.first, let color = colorOf(first) else { return (text, sources, nil) }
        // One color per line: the first one's.
        runs = runs.filter { colorOf($0).map { $0.distance(to: color) < 0.2 } ?? false }
        var result = ""
        var resultSources: [Range<String.Index>] = []
        for index in characters.indices {
            if runs.contains(where: { $0.lowerBound == index }) {
                result.append("⟨")
                resultSources.append(sources[index])
            }
            result.append(characters[index])
            resultSources.append(sources[index])
            if runs.contains(where: { $0.upperBound == index }) {
                result.append("⟩")
                resultSources.append(sources[index])
            }
        }
        return (result, resultSources, color)
    }

    /// Whether the text is only inline code ("`8bd26da`"): there's nothing
    /// to translate, and the original stays as it is, link and all.
    static func isOnlyCode(_ text: String) -> Bool {
        text.contains("`") && !hasWords(text.replacing(#/`[^`]*`/#, with: ""))
    }

    /// A character of a Latin word, a name or a path ("nature-server#29109").
    private static func isWordCharacter(_ character: Character) -> Bool {
        character.isASCII && !character.isWhitespace && character != "`" && character != "（" && character != "("
    }

    /// Puts inline code (GitHub's `code`, on its own background) between
    /// backticks, which tell the translation to keep it as it is. The code is
    /// read again without language correction, which changes code ("Botton"
    /// for "Bottom", "：" for ":").
    private static func markingCode(
        _ known: [CodeSpan], in text: String, sources: [Range<String.Index>], candidate: VNRecognizedText,
        line: CGRect, image: CGImage, pixels: (CGRect) -> CGRect
    ) -> (String, [Range<String.Index>], [CodeSpan]) {
        let spans = known.filter { span in
            let overlap = min(span.rect.maxY, line.maxY) - max(span.rect.minY, line.minY)
            return overlap > min(span.rect.height, line.height) * 0.5 && span.rect.maxX > line.minX && span.rect.minX < line.maxX
        }
        guard !spans.isEmpty, !text.contains("`"), sources.count == text.count else { return (text, sources, []) }
        let characters = Array(text)
        let centers = sources.map { source in
            (try? candidate.boundingBox(for: source)?.boundingBox).map { pixels($0).midX }
        }
        func span(of index: Int) -> CGRect? {
            guard let center = centers[index] else { return nil }
            return spans.first { center > $0.rect.minX && center < $0.rect.maxX }?.rect
        }
        var result = ""
        var resultSources: [Range<String.Index>] = []
        var index = 0
        var marked: [CodeSpan] = []
        while index < characters.count {
            // A bullet Vision puts on the code is no part of it.
            guard !characters[index].isWhitespace, !"•・·◦".contains(characters[index]), let rect = span(of: index) else {
                result.append(characters[index])
                resultSources.append(sources[index])
                index += 1
                continue
            }
            var end = index
            while end + 1 < characters.count, characters[end + 1].isWhitespace || span(of: end + 1) == rect {
                end += 1
            }
            while characters[end].isWhitespace { end -= 1 }
            // Vision's boxes can be off by a letter at the end ("….tsx" + "x").
            while end + 1 < characters.count, characters[end + 1].isASCII,
                  characters[end + 1].isLetter || characters[end + 1].isNumber {
                end += 1
            }
            let runEnd = end
            var original = halfWidth(String(characters[index...end]))
            var code = original
            if !original.contains(where: { $0.isLetter && isCJK($0) }), let read = reading(rect, in: image) {
                // Vision put a word next to the code on it ("/ docs/"): it
                // goes back outside.
                if read != original, let range = original.range(of: read),
                   original[..<range.lowerBound].last.map({ $0 == " " }) ?? true,
                   original[range.upperBound...].first.map({ $0 == " " }) ?? true {
                    let before = original[..<range.lowerBound].count
                    for offset in 0..<before {
                        result.append(characters[index + offset])
                        resultSources.append(sources[index + offset])
                    }
                    index += before
                    end -= original[range.upperBound...].count
                    original = read
                }
                code = choosing(read, over: original)
            }
            result.append("`")
            resultSources.append(sources[index])
            let count = end - index + 1
            for (offset, character) in code.enumerated() {
                result.append(character)
                resultSources.append(sources[index + min(count - 1, offset * count / max(code.count, 1))])
            }
            result.append("`")
            resultSources.append(sources[end])
            // What Vision put on the code after it goes back outside too.
            for offset in (end + 1)..<(runEnd + 1) {
                result.append(characters[offset])
                resultSources.append(sources[offset])
            }
            index = runEnd + 1
            if let span = spans.first(where: { $0.rect == rect }) { marked.append(span) }
        }
        return marked.isEmpty ? (text, sources, []) : (result, resultSources, marked)
    }

    /// The text in `rect` read as code: in English, without language
    /// correction, with plain punctuation.
    static func reading(_ rect: CGRect, in image: CGImage) -> String? {
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        guard let crop = image.cropping(to: rect.intersection(bounds).integral) else { return nil }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-US"]
        guard (try? VNImageRequestHandler(cgImage: crop).perform([request])) != nil,
              let results = request.results, !results.isEmpty
        else { return nil }
        // Vision may cut it in pieces at wide spaces ("() =>").
        let read = results.sorted { $0.boundingBox.minX < $1.boundingBox.minX }
            .compactMap { $0.topCandidates(1).first?.string.trimmingCharacters(in: .whitespaces) }
            .joined(separator: " ")
        return read.isEmpty ? nil : halfWidth(read.replacingOccurrences(of: "‹", with: "<").replacingOccurrences(of: "›", with: ">"))
    }

    /// The code's second reading, or the first: without correction, Vision
    /// sometimes drops a character ("=>"), or reads something else entirely.
    static func choosing(_ read: String, over original: String) -> String {
        if isSubsequence(read.filter { $0 != " " }, of: original.filter { $0 != " " }) { return original }
        let ratio = Double(read.count) / Double(max(original.count, 1))
        return ratio > 0.6 && ratio < 1.6 ? read : original
    }

    /// Code read as Japanese gets full-width punctuation ("：", "（）"):
    /// back to plain characters.
    static func halfWidth(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.map { scalar in
            switch scalar.value {
            case 0xFF01...0xFF5E: Unicode.Scalar(scalar.value - 0xFEE0)!
            case 0x3000: " "
            default: scalar
            }
        }))
    }

    static func isSubsequence(_ short: String, of long: String) -> Bool {
        var rest = Substring(long)
        for character in short {
            guard let found = rest.firstIndex(of: character) else { return false }
            rest = rest[rest.index(after: found)...]
        }
        return true
    }

    /// The inline code in a line: runs of one flat shade of the page's
    /// color, as wide as a short word at least, with the page's color right
    /// before and after (a badge's two halves touch each other instead), and
    /// little room around the text (unlike a button).
    static func codeSpans(in line: CGRect, sampler: PixelSampler) -> [CodeSpan] {
        let height = line.height
        // Wider than the line: Vision cuts lines where code starts, so a
        // piece can be all inside the code's background.
        let page = sampler.background(around: line.insetBy(dx: -height * 0.6, dy: -height * 0.6))
        let rows = Int(line.minY + height * 0.15)..<Int(line.maxY - height * 0.15)
        guard rows.count >= 4 else { return [] }
        let start = Int(line.minX - height)
        let fills: [RGB?] = (start..<Int(line.maxX + height)).map { x in
            let common = sampler.commonColor(x: x, rows: rows)
            return common.share >= 0.4 ? common.color : nil
        }
        func isPage(_ range: Range<Int>) -> Bool {
            range.clamped(to: fills.indices).contains { fills[$0].map { $0.distance(to: page) < 0.025 } ?? false }
        }
        // Letters on the code take a few columns where the background isn't
        // the most common color.
        let longestBreak = Int(height * 0.4)
        var spans: [CodeSpan] = []
        var index = 0
        while index < fills.count {
            // A shade of the page's color: a solid icon or a colored button differ
            // much more.
            guard let color = fills[index], (0.04...0.3).contains(color.distance(to: page)), isPage((index - 3)..<index) else {
                index += 1
                continue
            }
            var last = index
            var next = index + 1
            while next < fills.count, next - last <= longestBreak {
                if let fill = fills[next] {
                    if fill.distance(to: color) < 0.025 { last = next } else if fill.distance(to: page) < 0.025 { break }
                }
                next += 1
            }
            // A button has wide padding around its text; code a narrow one.
            let box = CGRect(x: start + index, y: rows.lowerBound, width: last - index + 1, height: rows.count)
            let ink = sampler.inkColumns(in: box, background: color)
            let firstInk = ink.firstIndex(of: true) ?? 0
            let isNarrow = if let end = ink.lastIndex(of: true) {
                CGFloat(firstInk) < height * 0.7 && CGFloat(ink.count - 1 - end) < height * 0.7
            } else {
                false
            }
            if isNarrow, isPage((last + 1)..<(last + 4)), CGFloat(last - index + 1) >= height * 0.8 {
                // As tall as its background, which Vision's piece may not be,
                // measured past the rounded corners, before the text.
                let x = start + index + max(1, firstInk - 2)
                func isCode(_ y: Int) -> Bool { sampler.commonColor(x: x, rows: y..<(y + 1)).color.distance(to: color) < 0.025 }
                var top = Int(line.midY), bottom = Int(line.midY)
                while isCode(top - 1), CGFloat(top) > line.minY - height { top -= 1 }
                while isCode(bottom + 1), CGFloat(bottom) < line.maxY + height { bottom += 1 }
                let rect = CGRect(x: start + index, y: top, width: last - index + 1, height: bottom - top + 1)
                    .union(CGRect(x: CGFloat(start + index), y: line.minY, width: 1, height: line.height))
                spans.append(CodeSpan(rect: rect, background: color, page: page))
            }
            index = last + 1
        }
        return spans
    }

    /// Puts the icons outside every line (at the start or end of one) back
    /// on the nearest line of their row, then joins the text read apart on
    /// each side of an icon.
    static func attaching(_ known: [CGRect], to found: [TextLine]) -> [TextLine] {
        var lines = found
        for rect in known where !lines.contains(where: { $0.icons.contains(rect) }) {
            let nearest = lines.indices.compactMap { index -> (index: Int, distance: CGFloat, isAfter: Bool)? in
                let line = lines[index].rect
                let overlap = min(rect.maxY, line.maxY) - max(rect.minY, line.minY)
                guard overlap > min(rect.height, line.height) * 0.5 else { return nil }
                let after = rect.minX - line.maxX
                let before = line.minX - rect.maxX
                if after > -2, after < line.height * 2 { return (index, after, true) }
                if before > -2, before < line.height * 2 { return (index, before, false) }
                return nil
            }.min { $0.distance < $1.distance }
            guard let nearest else { continue }
            let line = lines[nearest.index]
            lines[nearest.index] = nearest.isAfter
                ? TextLine(text: line.text + " " + String(icon), rect: line.rect.union(rect), icons: line.icons + [rect], code: line.code, color: line.color)
                : TextLine(text: String(icon) + " " + line.text, rect: line.rect.union(rect), icons: [rect] + line.icons, code: line.code, color: line.color)
        }
        var rows: [TextLine] = []
        for line in lines.sorted(by: { $0.rect.minX < $1.rect.minX }) {
            let index = rows.lastIndex { row in
                let overlap = min(row.rect.maxY, line.rect.maxY) - max(row.rect.minY, line.rect.minY)
                let gap = line.rect.minX - row.rect.maxX
                return overlap > min(row.rect.height, line.rect.height) * 0.5
                    && gap > -min(row.rect.height, line.rect.height) * 0.5 && gap < max(row.rect.height, line.rect.height)
                    && (row.text.last == icon || line.text.first == icon)
            }
            if let index {
                rows[index] = TextLine(
                    text: rows[index].text + " " + line.text,
                    rect: rows[index].rect.union(line.rect),
                    icons: rows[index].icons + line.icons,
                    code: rows[index].code + line.code,
                    color: rows[index].color ?? line.color,
                    style: rows[index].style ?? line.style
                )
            } else {
                rows.append(line)
            }
        }
        return rows
    }

    /// Vision doesn't know ⌘ and reads it as something close: "8", two
    /// digits ("86"), or a kana before a capital letter ("みC"). Where the ink
    /// there is one glyph, square and the same flipped either way, like ⌘
    /// and unlike digits and kana, it's ⌘ again, so shortcuts stay shortcuts
    /// in the translation.
    private static func commandKeys(
        in candidate: VNRecognizedText, line: CGRect, sampler: PixelSampler, pixels: (CGRect) -> CGRect
    ) -> (text: String, sources: [Range<String.Index>]) {
        let text = candidate.string
        let background = sampler.background(around: line)
        func isCommandKey(_ range: Range<String.Index>, searchingAround: Bool) -> Bool {
            guard let box = try? candidate.boundingBox(for: range)?.boundingBox else { return false }
            let glyph = glyphColumns(pixels(box), in: line, sampler: sampler)
            let ink = inkRect(from: glyph.lowerBound, to: glyph.upperBound, in: line, sampler: sampler)
            if isCommandKeyShape(ink, mask: sampler.inkMask(in: ink, background: background)) { return true }
            guard searchingAround else { return false }
            // In tight Japanese text the next glyph can touch ⌘ ("⌘を"), and
            // Vision's box can be a character off: look for a square of ink
            // around the box instead.
            let size = ink.height
            guard size >= 6 else { return false }
            let area = pixels(box)
            for width in stride(from: (size * 0.8).rounded(), through: (size * 1.2).rounded(), by: 1) {
                for x in stride(from: (area.minX - width).rounded(), through: area.maxX, by: 1) {
                    let square = CGRect(x: x, y: ink.minY, width: width, height: size)
                    let mask = sampler.inkMask(in: square, background: background)
                    // The ink must reach both sides: a narrow 8 alone isn't ⌘.
                    guard mask.contains(where: { $0.first == true }), mask.contains(where: { $0.last == true }) else { continue }
                    if symmetry(of: mask) > 0.8, hasOpenSides(mask) { return true }
                }
            }
            return false
        }
        var result = ""
        var sources: [Range<String.Index>] = []
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.index(after: index)
            if next < text.endIndex, isDigitPair(in: text, at: index) {
                let pair = index..<text.index(after: next)
                if isCommandKey(pair, searchingAround: true) {
                    result.append("⌘")
                    sources.append(pair)
                    index = pair.upperBound
                    continue
                }
            }
            let character = text[index]
            let isLoneEight = isLoneEight(in: text, at: index)
            let mayBeCommandKey = isLoneEight || isCommandKeyPosition(in: text, at: index)
            result.append(mayBeCommandKey && isCommandKey(index..<next, searchingAround: isLoneEight) ? "⌘" : character)
            sources.append(index..<next)
            index = next
        }
        return (result, sources)
    }

    /// An "8" on its own ("選び、8を", "8C"), not in a number or a word
    /// ("1728x", "se8-73", "18:14").
    static func isLoneEight(in text: String, at index: String.Index) -> Bool {
        guard text[index] == "8" else { return false }
        if index > text.startIndex {
            let previous = text[text.index(before: index)]
            if previous.isASCII, previous.isLetter || previous.isNumber || previous == ":" || previous == "." { return false }
        }
        let next = text.index(after: index)
        guard next < text.endIndex else { return true }
        let following = text[next]
        return !(following.isASCII && (following.isNumber || following.isLowercase || following == ":" || following == "." || following == "-"))
    }

    /// Two digits on their own right before a capital letter ("（86CC）"),
    /// not part of a longer number or a time ("23:02").
    static func isDigitPair(in text: String, at index: String.Index) -> Bool {
        let next = text.index(after: index)
        guard next < text.endIndex, text[index].isASCII, text[index].isNumber,
              text[next].isASCII, text[next].isNumber else { return false }
        if index > text.startIndex {
            let previous = text[text.index(before: index)]
            if previous.isASCII, previous.isLetter || previous.isNumber || previous == ":" || previous == "." { return false }
        }
        let after = text.index(after: next)
        return after < text.endIndex && text[after].isASCII && text[after].isUppercase
    }

    /// Vision's box for a character can take in the edge of its neighbors:
    /// keeps the run of inked columns around its middle.
    private static func glyphColumns(_ box: CGRect, in line: CGRect, sampler: PixelSampler) -> Range<CGFloat> {
        let part = CGRect(x: box.minX, y: line.minY, width: box.width, height: line.height)
        let ink = sampler.inkColumns(in: part, background: sampler.background(around: line))
        guard !ink.isEmpty else { return box.minX..<box.maxX }
        // The inked column nearest the middle, then as far as the ink goes.
        let middle = ink.count / 2
        guard let center = ink.indices.filter({ ink[$0] }).min(by: { abs($0 - middle) < abs($1 - middle) }) else {
            return box.minX..<box.maxX
        }
        var first = center, last = center
        while first > 0, ink[first - 1] { first -= 1 }
        while last < ink.count - 1, ink[last + 1] { last += 1 }
        return (part.minX + CGFloat(first))..<(part.minX + CGFloat(last + 1))
    }

    /// A non-Latin character Vision may have put for ⌘ ("み"), right before a
    /// capital letter or digit that ends a word ("みC を"), not before a word
    /// in capitals ("のCPU").
    static func isCommandKeyPosition(in text: String, at index: String.Index) -> Bool {
        let character = text[index]
        guard !character.isASCII, !character.isWhitespace, !character.isPunctuation else { return false }
        let next = text.index(after: index)
        guard next < text.endIndex, text[next].isASCII, text[next].isUppercase || text[next].isNumber else { return false }
        let after = text.index(after: next)
        if after < text.endIndex, text[after].isASCII, text[after].isLetter || text[after].isNumber { return false }
        return true
    }

    /// ⌘ is about as wide as it's tall (an 8 is half as wide) and looks the
    /// same flipped left to right and top to bottom (kana don't).
    static func isCommandKeyShape(_ ink: CGRect, mask: [[Bool]]) -> Bool {
        guard ink.height > 0 else { return false }
        let ratio = ink.width / ink.height
        guard ratio > 0.8, ratio < 1.25 else { return false }
        return symmetry(of: mask) > 0.75 && hasOpenSides(mask)
    }

    /// ⌘'s loops sit in its corners, with nothing between them on the outer
    /// edges, unlike boxed kanji such as 回 and 口.
    static func hasOpenSides(_ mask: [[Bool]]) -> Bool {
        let height = mask.count
        guard height >= 3, let width = mask.first?.count, width >= 3 else { return false }
        let edge = max(1, width / 8)
        let middle = (height * 2 / 5)..<(height * 3 / 5 + 1)
        let left = middle.filter { y in mask[y].prefix(edge).contains(true) }.count
        let right = middle.filter { y in mask[y].suffix(edge).contains(true) }.count
        return Double(max(left, right)) < Double(middle.count) * 0.5
    }

    /// How much of the ink stays ink when flipped, the worse of the two flips.
    static func symmetry(of mask: [[Bool]]) -> Double {
        let height = mask.count
        guard height > 0, let width = mask.first?.count, width > 0 else { return 0 }
        var ink = 0, horizontal = 0, vertical = 0
        for y in 0..<height {
            for x in 0..<width where mask[y][x] {
                ink += 1
                if mask[y][width - 1 - x] { horizontal += 1 }
                if mask[height - 1 - y][x] { vertical += 1 }
            }
        }
        guard ink > 0 else { return 0 }
        return Double(min(horizontal, vertical)) / Double(ink)
    }

    /// An icon read as symbols ("◎", "※"), or as one character with a count
    /// ("日 2", "日2"). A plain number ("1"), a lone kana ("を") or a
    /// Japanese mark ("ー") is text.
    static func isDecoration(_ text: Substring) -> Bool {
        // An icon found as one stays in the text, shown again in the
        // translation.
        if text.contains(icon) { return false }
        let visible = text.unicodeScalars.filter { !CharacterSet.whitespaces.contains($0) }
        let letters = visible.filter { CharacterSet.letters.contains($0) }.count
        let digits = visible.filter { CharacterSet.decimalDigits.contains($0) }.count
        switch letters {
        case 0:
            // Symbols such as ◎ ※ ● ★, not ordinary punctuation ("13:58").
            let isJapaneseMark = { (scalar: Unicode.Scalar) in (0x3000...0x30FF).contains(scalar.value) || (0xFF00...0xFFEF).contains(scalar.value) }
            return visible.contains { !$0.isASCII && !isJapaneseMark($0) }
        case 1:
            return digits > 0
        default:
            return false
        }
    }

    private static let closingPunctuation: Set<Swift.Character> = ["。", "、", "，", "．", "」", "』", "）", "】", "〕", "！", "？", "・"]
    private static let openingPunctuation: Set<Swift.Character> = ["「", "『", "（", "【", "〔", "・"]

    /// Where a line has a wide empty gap (at least 30% of its height), as the
    /// x of each gap's middle: Vision reads a row as one line even across
    /// columns, or with an icon and a count after a title ("◎ Title  💬 2").
    static func gaps(in rect: CGRect, sampler: PixelSampler) -> [(midX: CGFloat, width: CGFloat)] {
        let background = sampler.background(around: rect)
        let ink = sampler.inkColumns(in: rect, background: background)
        guard let first = ink.firstIndex(of: true), let last = ink.lastIndex(of: true) else { return [] }
        var gaps: [(midX: CGFloat, width: CGFloat)] = []
        var start: Int?
        for x in first...last {
            if !ink[x] {
                if start == nil { start = x }
            } else if let gapStart = start {
                if CGFloat(x - gapStart) >= rect.height * 0.3 {
                    gaps.append((rect.minX + CGFloat(gapStart + x) / 2, CGFloat(x - gapStart)))
                }
                start = nil
            }
        }
        return gaps
    }

    /// The ink between two x positions of a line, in both directions.
    static func inkRect(from minX: CGFloat, to maxX: CGFloat, in line: CGRect, sampler: PixelSampler) -> CGRect {
        let columns = inkBounds(from: minX, to: maxX, in: line, sampler: sampler)
        let background = sampler.background(around: line)
        let rows = (Int(line.minY)..<Int(line.maxY)).filter { y in
            sampler.inkColumns(in: CGRect(x: columns.minX, y: CGFloat(y), width: columns.width, height: 1), background: background).contains(true)
        }
        guard let top = rows.first, let bottom = rows.last else { return columns }
        return CGRect(x: columns.minX, y: CGFloat(top), width: columns.width, height: CGFloat(bottom - top + 1))
    }

    /// The part of the line between two x positions that has ink.
    static func inkBounds(from minX: CGFloat, to maxX: CGFloat, in line: CGRect, sampler: PixelSampler) -> CGRect {
        let part = CGRect(x: minX, y: line.minY, width: maxX - minX, height: line.height)
        let ink = sampler.inkColumns(in: part, background: sampler.background(around: line))
        guard let first = ink.firstIndex(of: true), let last = ink.lastIndex(of: true) else { return part }
        return CGRect(x: minX + CGFloat(first), y: line.minY, width: CGFloat(last - first + 1), height: line.height)
    }

    /// Groups lines that continue each other: the next line starts at about
    /// the same left edge, right under the previous one, at the same size,
    /// in the same color and weight.
    /// Lines in other columns, or after a bigger gap, start a new block.
    /// A list item ("・ …", "1. …") always starts a block, and its next
    /// lines may start further right, under its text.
    static func blocks(from lines: [TextLine]) -> [TextBlock] {
        let sorted = attachingFragments(attachingMarkers(lines)).sorted { ($0.rect.minY, $0.rect.minX) < ($1.rect.minY, $1.rect.minX) }
        var blocks: [TextBlock] = []
        for line in sorted {
            let height = line.rect.height
            // Code alone on its line ("`8bd26da`", a commit's link) is a
            // block of its own.
            let candidates = listMarker(in: line.text) != nil || isOnlyCode(line.text) ? [] : blocks.indices.filter { index in
                guard let previous = blocks[index].lines.last, !isOnlyCode(previous.text) else { return false }
                let gap = line.rect.minY - previous.rect.maxY
                let sameSize = abs(previous.rect.height - height) < 0.35 * max(previous.rect.height, height)
                // After a bullet, the next line starts under the item's
                // text, further right.
                let indent = blocks[index].lines.count == 1 && blocks[index].marker != nil ? height * 1.5 : 0
                let offset = line.rect.minX - previous.rect.minX
                let aligned = offset > -height && offset < height + indent
                let sameStyle = if let first = previous.style, let second = line.style { first.matches(second) } else { true }
                return sameSize && sameStyle && aligned && gap > -0.3 * height && gap < 0.8 * height
            }
            let nearest = candidates.min { first, second in
                line.rect.minY - blocks[first].lines.last!.rect.maxY
                    < line.rect.minY - blocks[second].lines.last!.rect.maxY
            }
            if let nearest {
                blocks[nearest].lines.append(line)
            } else {
                blocks.append(TextBlock(lines: [line]))
            }
        }
        return blocks
    }

    /// Vision sometimes reads a bullet on its own, apart from its line ("•"
    /// left of "V2は…"): it goes back before the text on the same row, to
    /// its right.
    static func attachingMarkers(_ lines: [TextLine]) -> [TextLine] {
        var lines = lines
        let markers = lines.indices.filter { index in
            let text = lines[index].text.trimmingCharacters(in: .whitespaces)
            return text.count == 1 && listMarker(in: text + " x") != nil
        }
        var attached: Set<Int> = []
        for index in markers {
            let marker = lines[index]
            let height = marker.rect.height
            let next = lines.indices
                .filter { other in
                    let line = lines[other]
                    let overlap = min(marker.rect.maxY, line.rect.maxY) - max(marker.rect.minY, line.rect.minY)
                    let gap = line.rect.minX - marker.rect.maxX
                    return other != index && !markers.contains(other)
                        && overlap > min(height, line.rect.height) * 0.5 && gap > -2 && gap < height * 2
                }
                .min { lines[$0].rect.minX < lines[$1].rect.minX }
            guard let next else { continue }
            lines[next] = TextLine(
                text: marker.text.trimmingCharacters(in: .whitespaces) + " " + lines[next].text,
                rect: lines[next].rect.union(marker.rect),
                icons: lines[next].icons,
                code: lines[next].code,
                color: lines[next].color,
                style: lines[next].style
            )
            attached.insert(index)
        }
        return lines.indices.filter { !attached.contains($0) }.map { lines[$0] }
    }

    /// Vision sometimes reads the end of a line apart ("…EndpointHealth",
    /// "を", "3.2"): a piece without words right after a line, on the same
    /// row, goes back at its end. Pieces with words stay apart: they may be
    /// menu items or another column.
    static func attachingFragments(_ lines: [TextLine]) -> [TextLine] {
        var rows: [TextLine] = []
        for line in lines.sorted(by: { $0.rect.minX < $1.rect.minX }) {
            let index = rows.lastIndex { row in
                let overlap = min(row.rect.maxY, line.rect.maxY) - max(row.rect.minY, line.rect.minY)
                let height = min(row.rect.height, line.rect.height)
                let gap = line.rect.minX - row.rect.maxX
                guard overlap > height * 0.5 else { return false }
                // Cut where inline code starts or ends, with its padding
                // and the spacing Japanese text puts around it.
                if !row.code.isEmpty || !line.code.isEmpty,
                   gap > -height * 0.3, gap < max(row.rect.height, line.rect.height) * 2.5 {
                    return true
                }
                guard gap < height else { return false }
                // Read twice, at the end of one and the start of the other
                // ("…見るなら ca4b9b78aa", "ca4b9b78aa（Watch…").
                if gap <= -height * 0.3 { return repeated(row.text, line.text) > 0 }
                if hasWords(row.text), !hasWords(line.text) || line.text.count <= 2 { return true }
                // "V2" and "に合わせる作業", read apart at the switch
                // between Latin and Japanese; menu items are one or the other.
                let sameSize = abs(row.rect.height - line.rect.height) < height * 0.2
                guard sameSize, gap < height * 0.6, let last = row.text.last, let next = line.text.first else { return false }
                return isCJK(last) != isCJK(next) && (last.isLetter || last.isNumber) && (next.isLetter || next.isNumber)
            }
            if let index {
                // Vision sometimes reads the line's bullet again on a later
                // piece ("• `ca4b9b78aa`").
                let rest = line.text.first == "•" ? String(line.text.dropFirst().drop { $0 == " " }) : line.text
                let repeated = repeated(rows[index].text, rest)
                rows[index] = TextLine(
                    text: join(rows[index].text, String(rest.dropFirst(repeated))),
                    rect: rows[index].rect.union(line.rect),
                    icons: rows[index].icons + line.icons,
                    code: rows[index].code + line.code,
                    color: rows[index].color ?? line.color,
                    style: rows[index].style ?? line.style
                )
            } else {
                rows.append(line)
            }
        }
        return rows
    }

    /// How many characters at the start of `second` repeat the end of
    /// `first`, after up to two more ("・" read again before it): 0 below 3,
    /// too few to tell.
    static func repeated(_ first: String, _ second: String) -> Int {
        for skipped in 0...2 {
            let rest = second.dropFirst(skipped).drop { $0 == " " }
            let longest = min(first.count, rest.count)
            guard longest >= 3 else { continue }
            if let count = (3...longest).last(where: { first.hasSuffix(rest.prefix($0)) }) {
                return second.count - rest.count + count
            }
        }
        return 0
    }

    /// The bullet ("・", "•", "-") or number ("1.", "2)", "①") a list item
    /// starts with, and where its text starts.
    static func listMarker(in text: String) -> (marker: String, end: String.Index)? {
        guard let first = text.first else { return nil }
        let afterFirst = text.index(after: text.startIndex)
        let isSpaceNext = afterFirst < text.endIndex && text[afterFirst].isWhitespace
        // "。" is "◦" as Vision reads it: no line of text starts with it.
        let marker: String.Index? = if "・•●○◦▪■□◆◇▶►。".contains(first) {
            afterFirst
        } else if "-–".contains(first), isSpaceNext || (afterFirst < text.endIndex && !text[afterFirst].isASCII) {
            // "- Item", "-項目"; not "-5".
            afterFirst
        } else if "*＊".contains(first), isSpaceNext || !text[afterFirst...].contains(where: { "*＊".contains($0) }) {
            // "*開発者", "*CIは" as Vision reads "* 開発者"; not "*Note*".
            afterFirst
        } else if ("\u{2460}"..."\u{2473}").contains(String(first)) {
            afterFirst
        } else if let match = text.prefixMatch(of: #/[(（]?[0-9]{1,2}[.．)）]/#),
                  let next = text[match.range.upperBound...].first, next.isWhitespace || !next.isASCII {
            // "1. Item", "2．項目", or "3.電源" as Vision reads "3. 電源";
            // not "1.5 kg".
            match.range.upperBound
        } else {
            nil
        }
        guard let marker else { return nil }
        let start = text[marker...].firstIndex { !$0.isWhitespace } ?? text.endIndex
        guard start < text.endIndex else { return nil }
        return (String(text[..<marker]), start)
    }

    /// How a list marker is shown before the translation: numbers as they
    /// are, every bullet ("・", "-", "■") as "•", which reads in any language,
    /// hollow ones as "◦", and a toggle's "▶" as it is.
    static func shownMarker(_ marker: String) -> String {
        guard let first = marker.first else { return marker }
        let isNumber = first.isNumber || first == "(" || ("\u{2460}"..."\u{2473}").contains(String(first))
        if isNumber || "▶►".contains(first) { return marker }
        // Hollow bullets mark a nested list ("。" is how Vision reads "◦").
        return "。○◦".contains(first) ? "◦" : "•"
    }

    /// Joins two lines of one block: Japanese, Chinese and Korean wrap without
    /// a space, other languages with one.
    static func join(_ first: String, _ second: String) -> String {
        // Colored words that go on over the next line stay one run.
        if first.hasSuffix("⟩"), second.hasPrefix("⟨") {
            return join(String(first.dropLast()), String(second.dropFirst()))
        }
        guard let last = first.last, let next = second.first else { return first + second }
        if isCJK(last) || isCJK(next) { return first + second }
        // "well-" + "known": the hyphen is part of the word.
        if last == "-" { return first + second }
        return first + " " + second
    }

    /// Whether the text has any Japanese, Chinese or Korean.
    static func hasCJK(_ text: String) -> Bool {
        text.contains(where: isCJK)
    }

    /// Whether the language is Japanese, Chinese or Korean.
    static func isCJK(_ language: Locale.Language) -> Bool {
        [.japanese, .chinese, .korean].contains(language.languageCode)
    }

    private static func isCJK(_ character: Character) -> Bool {
        character.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3000...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xAC00...0xD7AF, 0xFF00...0xFFEF: true
            default: false
            }
        }
    }

    /// Whether a block is worth translating: at least 2 letters. "#", numbers,
    /// and an icon read as one character followed by a count are left alone.
    static func hasWords(_ text: String) -> Bool {
        text.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count >= 2
    }
}

// MARK: Pixels

struct RGB: Equatable, Sendable {
    var red: Double
    var green: Double
    var blue: Double

    /// The hue, in degrees.
    var hue: Double {
        let high = max(red, green, blue), low = min(red, green, blue)
        guard high > low else { return 0 }
        let range = high - low
        let hue = switch high {
        case red: (green - blue) / range
        case green: 2 + (blue - red) / range
        default: 4 + (red - green) / range
        }
        return (hue * 60 + 360).truncatingRemainder(dividingBy: 360)
    }

    func distance(to other: RGB) -> Double {
        let r = red - other.red, g = green - other.green, b = blue - other.blue
        return (r * r + g * g + b * b).squareRoot()
    }
}

/// Reads the colors around and inside the text, to cover the original with
/// its own background and draw the translation in its own color.
struct PixelSampler: Sendable {
    private let pixels: [UInt8]
    private let width: Int
    private let height: Int

    init?(_ image: CGImage) {
        let width = image.width
        let height = image.height
        self.width = width
        self.height = height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        self.pixels = pixels
    }

    /// `x` and `y` from the top left. The bitmap context's rows start at the top.
    private func pixel(_ x: Int, _ y: Int) -> RGB {
        let x = min(max(x, 0), width - 1), y = min(max(y, 0), height - 1)
        let offset = (y * width + x) * 4
        return RGB(red: Double(pixels[offset]) / 255, green: Double(pixels[offset + 1]) / 255, blue: Double(pixels[offset + 2]) / 255)
    }

    /// The most common color in column `x` over `rows`, and its share of the
    /// pixels. Colors a few steps apart count as one (a shared screen is
    /// compressed).
    func commonColor(x: Int, rows: Range<Int>) -> (color: RGB, share: Double) {
        let x = min(max(x, 0), width - 1)
        var buckets: [(key: Int, count: Int, red: Int, green: Int, blue: Int)] = []
        for y in rows {
            let offset = (min(max(y, 0), height - 1) * width + x) * 4
            let red = Int(pixels[offset]), green = Int(pixels[offset + 1]), blue = Int(pixels[offset + 2])
            let key = (red >> 2) << 12 | (green >> 2) << 6 | blue >> 2
            if let bucket = buckets.firstIndex(where: { $0.key == key }) {
                buckets[bucket].count += 1
                buckets[bucket].red += red
                buckets[bucket].green += green
                buckets[bucket].blue += blue
            } else {
                buckets.append((key, 1, red, green, blue))
            }
        }
        guard let best = buckets.max(by: { $0.count < $1.count }) else { return (RGB(red: 0, green: 0, blue: 0), 0) }
        let count = Double(best.count)
        return (
            RGB(red: Double(best.red) / count / 255, green: Double(best.green) / count / 255, blue: Double(best.blue) / count / 255),
            count / Double(rows.count)
        )
    }

    /// The most common color just outside the text: the median of each channel.
    func background(around rect: CGRect) -> RGB {
        let outer = rect.insetBy(dx: -3, dy: -3)
        var samples: [RGB] = []
        let step = max(1, Int(outer.width / 40))
        for x in stride(from: Int(outer.minX), through: Int(outer.maxX), by: step) {
            samples.append(pixel(x, Int(outer.minY)))
            samples.append(pixel(x, Int(outer.maxY)))
        }
        for y in stride(from: Int(outer.minY), through: Int(outer.maxY), by: max(1, Int(outer.height / 10))) {
            samples.append(pixel(Int(outer.minX), y))
            samples.append(pixel(Int(outer.maxX), y))
        }
        func median(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }
        return RGB(red: median(samples.map(\.red)), green: median(samples.map(\.green)), blue: median(samples.map(\.blue)))
    }

    /// Whether the ink in `rect` has several colors (an emoji), unlike text,
    /// which has one fading into the background, even a colored link.
    func isColorful(_ rect: CGRect, background: RGB) -> Bool {
        var ink: [RGB] = []
        for y in Int(rect.minY)..<Int(rect.maxY) {
            for x in Int(rect.minX)..<Int(rect.maxX) {
                let color = pixel(x, y)
                if color.distance(to: background) > 0.25 { ink.append(color) }
            }
        }
        guard ink.count >= 20, let extreme = ink.max(by: { $0.distance(to: background) < $1.distance(to: background) }) else {
            return false
        }
        // How far each is from the colors between the background and the
        // ink's strongest color.
        let axis = RGB(red: extreme.red - background.red, green: extreme.green - background.green, blue: extreme.blue - background.blue)
        let length = axis.red * axis.red + axis.green * axis.green + axis.blue * axis.blue
        let off = ink.filter { color in
            let t = ((color.red - background.red) * axis.red + (color.green - background.green) * axis.green
                + (color.blue - background.blue) * axis.blue) / max(length, 0.0001)
            let clamped = min(max(t, 0), 1)
            let onAxis = RGB(red: background.red + axis.red * clamped, green: background.green + axis.green * clamped, blue: background.blue + axis.blue * clamped)
            return color.distance(to: onAxis) > 0.2
        }
        // Emoji are vivid; a window's edge over text is gray.
        let vivid = off.filter { max($0.red, $0.green, $0.blue) - min($0.red, $0.green, $0.blue) > 0.3 }
        guard Double(off.count) / Double(ink.count) > 0.2, Double(vivid.count) / Double(ink.count) > 0.15 else { return false }
        // Several hues (a sun's yellow and orange), not one: a link's blue,
        // or a badge's orange, next to something dark.
        let hues = vivid.map(\.hue).sorted()
        return hues[hues.count * 9 / 10] - hues[hues.count / 10] >= 12
    }

    /// For each column of `rect`, whether it has vivid ink: an emoji's, or a
    /// link's.
    func vividColumns(in rect: CGRect, background: RGB) -> [Bool] {
        let minY = Int(rect.minY), maxY = Int(rect.maxY)
        return (Int(rect.minX)..<Int(rect.maxX)).map { x in
            (minY..<maxY).contains { y in
                let color = pixel(x, y)
                return color.distance(to: background) > 0.25
                    && max(color.red, color.green, color.blue) - min(color.red, color.green, color.blue) > 0.3
            }
        }
    }

    /// For each column of `rect`, whether it has any ink: a pixel clearly
    /// different from the background.
    func inkColumns(in rect: CGRect, background: RGB) -> [Bool] {
        let minY = Int(rect.minY), maxY = Int(rect.maxY)
        return (Int(rect.minX)..<Int(rect.maxX)).map { x in
            (minY..<maxY).contains { y in pixel(x, y).distance(to: background) > 0.25 }
        }
    }

    /// Which pixels of `rect` are ink, row by row from the top.
    func inkMask(in rect: CGRect, background: RGB) -> [[Bool]] {
        (Int(rect.minY)..<Int(rect.maxY)).map { y in
            (Int(rect.minX)..<Int(rect.maxX)).map { x in pixel(x, y).distance(to: background) > 0.25 }
        }
    }

    /// The text's color: the pixels inside that differ most from the background.
    func foreground(in rect: CGRect, background: RGB) -> RGB {
        var samples: [RGB] = []
        let step = max(1, Int(min(rect.width, rect.height) / 30))
        for y in stride(from: Int(rect.minY), to: Int(rect.maxY), by: step) {
            for x in stride(from: Int(rect.minX), to: Int(rect.maxX), by: step) {
                samples.append(pixel(x, y))
            }
        }
        let sorted = samples.sorted { $0.distance(to: background) > $1.distance(to: background) }
        let top = sorted.prefix(max(1, sorted.count / 20))
        guard !top.isEmpty, top[top.startIndex].distance(to: background) > 0.2 else {
            // No clear text color: pick black or white, whichever reads.
            let light = background.red * 0.3 + background.green * 0.59 + background.blue * 0.11 > 0.5
            return light ? RGB(red: 0, green: 0, blue: 0) : RGB(red: 1, green: 1, blue: 1)
        }
        let count = Double(top.count)
        return RGB(
            red: top.map(\.red).reduce(0, +) / count,
            green: top.map(\.green).reduce(0, +) / count,
            blue: top.map(\.blue).reduce(0, +) / count
        )
    }
}

