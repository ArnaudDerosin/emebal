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

    var rect: CGRect {
        lines.dropFirst().reduce(lines.first?.rect ?? .zero) { $0.union($1.rect) }
    }

    /// The height of one line: the translation is drawn at about this size.
    var lineHeight: CGFloat {
        let heights = lines.map(\.rect.height).sorted()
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
        // text next to them ("E", "日", "照" out of place): the image is read
        // again with the icons hidden, and each goes back by its place.
        let withoutIcons = found.map { TextLine(text: $0.text, rect: $0.rect) }
        guard let sampler = PixelSampler(image) else { return withoutIcons }
        let icons = found.flatMap(\.icons) + iconsBetween(found, sampler: sampler)
        guard !icons.isEmpty, let hidden = hiding(icons, in: image, sampler: sampler) else { return withoutIcons }
        return try recognize(hidden, languages: languages, icons: icons)
    }

    private static func cjkVisionLanguage(_ language: Locale.Language) -> String? {
        switch language.languageCode {
        case .japanese: "ja-JP"
        case .korean: "ko-KR"
        case .chinese: language.script == .hanTraditional ? "zh-Hant" : "zh-Hans"
        default: nil
        }
    }

    /// With `icons`, the image has them hidden: they're put back in the text
    /// by their place. Without, the icons found are only reported.
    private static func recognize(_ image: CGImage, languages: [String]?, icons known: [CGRect]? = nil) throws -> [TextLine] {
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
            let (text, sources, icons) = if let known {
                placing(known, in: keysText, sources: keysSources, candidate: candidate, line: lineRect, pixels: pixels)
            } else {
                (keysText, keysSources, iconShapes(in: keysText, sources: keysSources, candidate: candidate, line: lineRect, sampler: sampler, pixels: pixels))
            }
            let gapRanges = ScreenText.gaps(in: lineRect, sampler: sampler)
            let gaps = gapRanges.map(\.midX)
            guard !gaps.isEmpty else { return [TextLine(text: text, rect: lineRect, icons: icons)] }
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
            guard start > 0 || end < segments.count - 1 else { return [TextLine(text: text, rect: lineRect, icons: icons)] }
            func line(_ range: Range<String.Index>, parts: ClosedRange<Int>) -> TextLine {
                let ink = ScreenText.inkBounds(from: bounds[parts.lowerBound], to: bounds[parts.upperBound + 1], in: lineRect, sampler: sampler)
                let inside = icons.filter { $0.midX >= bounds[parts.lowerBound] && $0.midX <= bounds[parts.upperBound + 1] }
                return TextLine(text: String(text[range]), rect: ink, icons: inside)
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
        let clusters = inkClusters(in: line, sampler: sampler)
        guard clusters.count > 1 else { return [] }
        let heights = clusters.map(\.height).sorted()
        let textHeight = heights[heights.count / 2]
        // An icon has a space on each side; letters inside a word ("ig" in
        // "Original", as tall as the line with the dot and the tail) don't.
        let space = line.height * 0.2
        let shapes = clusters.indices.filter { index in
            let cluster = clusters[index]
            let before = index == 0 || cluster.minX - clusters[index - 1].maxX >= space
            let after = index == clusters.count - 1 || clusters[index + 1].minX - cluster.maxX >= space
            return before && after && isIcon(cluster, line: line, textHeight: textHeight)
        }.map { clusters[$0] }
        guard !shapes.isEmpty else { return [] }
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
            return isLikeIcon && !over.contains(where: \.isNumber)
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
    static func hiding(_ icons: [CGRect], in image: CGImage, sampler: PixelSampler) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let height = CGFloat(image.height)
        context.draw(image, in: CGRect(x: 0, y: 0, width: CGFloat(image.width), height: height))
        for rect in icons {
            let background = sampler.background(around: rect)
            context.setFillColor(red: background.red, green: background.green, blue: background.blue, alpha: 1)
            let cover = rect.insetBy(dx: -2, dy: -2)
            // CGContext's origin is at the bottom left.
            context.fill(CGRect(x: cover.minX, y: height - cover.maxY, width: cover.width, height: cover.height))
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
                ? TextLine(text: line.text + " " + String(icon), rect: line.rect.union(rect), icons: line.icons + [rect])
                : TextLine(text: String(icon) + " " + line.text, rect: line.rect.union(rect), icons: [rect] + line.icons)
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
                    icons: rows[index].icons + line.icons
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
    /// the same left edge, right under the previous one, at the same size.
    /// Lines in other columns, or after a bigger gap, start a new block.
    /// A list item ("・ …", "1. …") always starts a block, and its next
    /// lines may start further right, under its text.
    static func blocks(from lines: [TextLine]) -> [TextBlock] {
        let sorted = attachingFragments(attachingMarkers(lines)).sorted { ($0.rect.minY, $0.rect.minX) < ($1.rect.minY, $1.rect.minX) }
        var blocks: [TextBlock] = []
        for line in sorted {
            let height = line.rect.height
            let candidates = listMarker(in: line.text) != nil ? [] : blocks.indices.filter { index in
                guard let previous = blocks[index].lines.last else { return false }
                let gap = line.rect.minY - previous.rect.maxY
                let sameSize = abs(previous.rect.height - height) < 0.35 * max(previous.rect.height, height)
                // After a bullet, the next line starts under the item's
                // text, further right.
                let indent = blocks[index].lines.count == 1 && blocks[index].marker != nil ? height * 1.5 : 0
                let offset = line.rect.minX - previous.rect.minX
                let aligned = offset > -height && offset < height + indent
                return sameSize && aligned && gap > -0.3 * height && gap < 0.8 * height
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
                icons: lines[next].icons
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
                guard overlap > height * 0.5, gap > -height * 0.3, gap < height else { return false }
                if hasWords(row.text), !hasWords(line.text) || line.text.count <= 2 { return true }
                // "V2" and "に合わせる作業", read apart at the switch
                // between Latin and Japanese; menu items are one or the other.
                let sameSize = abs(row.rect.height - line.rect.height) < height * 0.2
                guard sameSize, gap < height * 0.6, let last = row.text.last, let next = line.text.first else { return false }
                return isCJK(last) != isCJK(next) && (last.isLetter || last.isNumber) && (next.isLetter || next.isNumber)
            }
            if let index {
                rows[index] = TextLine(
                    text: join(rows[index].text, line.text),
                    rect: rows[index].rect.union(line.rect),
                    icons: rows[index].icons + line.icons
                )
            } else {
                rows.append(line)
            }
        }
        return rows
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

struct RGB: Sendable {
    var red: Double
    var green: Double
    var blue: Double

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

