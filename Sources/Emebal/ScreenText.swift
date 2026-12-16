import CoreGraphics
import Foundation
import Vision

/// One line of text found in an image, with its rectangle in the image's
/// pixels (origin at the top left).
struct TextLine: Equatable, Sendable {
    var text: String
    var rect: CGRect
}

/// Lines that belong together (a paragraph, a table cell), translated as one
/// text so a sentence cut over two lines stays one sentence.
struct TextBlock: Equatable, Sendable {
    var lines: [TextLine]

    var text: String {
        lines.dropFirst().reduce(lines.first?.text ?? "") { joined, line in
            ScreenText.join(joined, line.text)
        }
    }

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
        let first = try recognize(image, languages: guess.map { [$0, "en-US"] })
        let text = first.map(\.text).joined(separator: "\n")
        guard let language = LanguageDetection.detect(text, userLanguages: userLanguages),
              let visionLanguage = cjkVisionLanguage(language),
              visionLanguage != guess
        else { return first }
        return try recognize(image, languages: [visionLanguage, "en-US"])
    }

    private static func cjkVisionLanguage(_ language: Locale.Language) -> String? {
        switch language.languageCode {
        case .japanese: "ja-JP"
        case .korean: "ko-KR"
        case .chinese: language.script == .hanTraditional ? "zh-Hant" : "zh-Hans"
        default: nil
        }
    }

    private static func recognize(_ image: CGImage, languages: [String]?) throws -> [TextLine] {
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
        return (request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string,
                  !text.trimmingCharacters(in: .whitespaces).isEmpty
            else { return nil }
            // Vision's rectangles are normalized, with the origin at the bottom left.
            let box = observation.boundingBox
            let rect = CGRect(
                x: box.minX * width,
                y: (1 - box.maxY) * height,
                width: box.width * width,
                height: box.height * height
            )
            return TextLine(text: text, rect: rect)
        }
    }

    /// Groups lines that continue each other: the next line starts at about
    /// the same left edge, right under the previous one, at the same size.
    /// Lines in other columns, or after a bigger gap, start a new block.
    static func blocks(from lines: [TextLine]) -> [TextBlock] {
        let sorted = lines.sorted { ($0.rect.minY, $0.rect.minX) < ($1.rect.minY, $1.rect.minX) }
        var blocks: [TextBlock] = []
        for line in sorted {
            let height = line.rect.height
            let candidates = blocks.indices.filter { index in
                guard let previous = blocks[index].lines.last else { return false }
                let gap = line.rect.minY - previous.rect.maxY
                let sameSize = abs(previous.rect.height - height) < 0.35 * max(previous.rect.height, height)
                let aligned = abs(previous.rect.minX - line.rect.minX) < height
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

    /// Joins two lines of one block: Japanese, Chinese and Korean wrap without
    /// a space, other languages with one.
    static func join(_ first: String, _ second: String) -> String {
        guard let last = first.last, let next = second.first else { return first + second }
        if isCJK(last) || isCJK(next) { return first + second }
        // "well-" + "known": the hyphen is part of the word.
        if last == "-" { return first + second }
        return first + " " + second
    }

    private static func isCJK(_ character: Character) -> Bool {
        character.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3000...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xAC00...0xD7AF, 0xFF00...0xFFEF: true
            default: false
            }
        }
    }

    /// Whether a block is worth translating: it has letters (not only "#",
    /// numbers or symbols).
    static func hasWords(_ text: String) -> Bool {
        text.unicodeScalars.contains { CharacterSet.letters.contains($0) }
    }
}
