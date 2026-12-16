import Foundation
import Observation

/// How a translation was asked for.
enum TranslationTrigger: String, Codable, Sendable {
    /// ⌘C C.
    case shortcut
    /// Translate Clipboard, in the menu.
    case menu
    /// An emebal://translate link, opened by another app or a script.
    case url
    /// Translate Screen Area, in the menu.
    case screen
}

/// One translation, as counted for the statistics. The text itself is never
/// kept: only its length and languages.
struct UsageEntry: Codable, Equatable, Sendable {
    var date: Date
    /// The detected language of the text ("ja", "zh-Hans"), nil when unknown.
    var source: String?
    /// The language translated into, as in `TargetLanguage.id`.
    var target: String
    var characters: Int
    var trigger: TranslationTrigger

    // Short keys: the file holds one entry per translation, for years.
    private enum CodingKeys: String, CodingKey {
        case date = "d", source = "s", target = "t", characters = "c", trigger = "m"
    }
}

extension UsageEntry {
    /// Text already in the language it was "translated" into, like English
    /// into English: nothing was translated, so it isn't counted.
    var isSameLanguage: Bool {
        guard let source else { return false }
        return LanguageDetection.isSame(Locale.Language(identifier: source), Locale.Language(identifier: target))
    }

    init(text: String, source: Locale.Language?, target: TargetLanguage, trigger: TranslationTrigger, date: Date = .now) {
        self.init(
            date: date,
            source: source?.minimalIdentifier,
            target: target.id,
            characters: text.count,
            trigger: trigger
        )
    }
}

/// Every translation made with Emebal, for the statistics window. Saved as a
/// small JSON file in Application Support, on this Mac only.
@MainActor
@Observable
final class UsageLog {
    static let shared = UsageLog(fileURL: defaultFileURL)

    nonisolated static var defaultFileURL: URL {
        URL.applicationSupportDirectory
            .appending(path: "Emebal", directoryHint: .isDirectory)
            .appending(path: "usage.json")
    }

    private(set) var entries: [UsageEntry]
    @ObservationIgnored private let fileURL: URL

    init(fileURL: URL) {
        self.fileURL = fileURL
        entries = (try? Data(contentsOf: fileURL))
            .flatMap { try? JSONDecoder().decode([UsageEntry].self, from: $0) } ?? []
    }

    func record(_ entry: UsageEntry) {
        guard !entry.isSameLanguage else { return }
        entries.append(entry)
        save()
    }

    func clear() {
        entries = []
        try? FileManager.default.removeItem(at: fileURL)
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try JSONEncoder().encode(entries).write(to: fileURL, options: .atomic)
        } catch {
            // The statistics are a bonus: failing to save them must never get
            // in the way of a translation.
        }
    }
}

/// The time span of the activity chart.
enum StatsPeriod: String, CaseIterable, Identifiable, Sendable {
    /// Today, hour by hour.
    case today
    /// The last 7 days, day by day.
    case week
    /// The last 30 days, day by day.
    case month

    var id: String { rawValue }

    var barUnit: Calendar.Component {
        self == .today ? .hour : .day
    }
}

/// Everything the statistics window shows, worked out from the log.
struct UsageStats {
    struct Bar: Identifiable, Equatable {
        let start: Date
        let count: Int
        var id: Date { start }
    }

    struct Day: Identifiable, Equatable {
        let date: Date
        let count: Int
        var id: Date { date }
    }

    struct LanguagePair: Identifiable, Equatable {
        /// Nil for "Other", which groups the less used pairs.
        let source: String?
        let target: String?
        let count: Int
        var isOther: Bool { target == nil }
        var id: String { isOther ? "other" : "\(source ?? "?")>\(target ?? "")" }

        /// "Japanese → English", "Other", or "Unknown language → English"
        /// when the source wasn't detected.
        var name: String {
            guard let target else { return String(localized: "Other") }
            let sourceName = source
                .map { LanguageDetection.name(of: Locale.Language(identifier: $0)) }
                ?? String(localized: "Unknown language")
            let targetName = LanguageDetection.name(of: Locale.Language(identifier: target))
            return String(localized: "\(sourceName) → \(targetName)")
        }
    }

    /// How much text that is, in something easier to picture.
    enum TextAmount: Equatable {
        case lessThanAPage
        case pages(Int)
        case novels(Int)
    }

    /// A manuscript page holds about 1,800 characters; a novel, about 500,000.
    static let charactersPerPage = 1_800
    static let charactersPerNovel = 500_000

    let entries: [UsageEntry]
    let now: Date
    let calendar: Calendar
    /// Translations per day, keyed by the start of the day.
    private let perDay: [Date: Int]

    init(entries: [UsageEntry], now: Date = .now, calendar: Calendar = .current) {
        // Same-language entries saved before they stopped being counted.
        let entries = entries.filter { !$0.isSameLanguage }
        self.entries = entries
        self.now = now
        self.calendar = calendar
        perDay = entries.reduce(into: [:]) { counts, entry in
            counts[calendar.startOfDay(for: entry.date), default: 0] += 1
        }
    }

    var isEmpty: Bool { entries.isEmpty }
    var total: Int { entries.count }
    var today: Int { count(inThis: .day) }
    var thisWeek: Int { count(inThis: .weekOfYear) }
    var thisMonth: Int { count(inThis: .month) }
    var firstDate: Date? { entries.map(\.date).min() }
    var characters: Int { entries.reduce(0) { $0 + $1.characters } }

    private func count(inThis component: Calendar.Component) -> Int {
        guard let interval = calendar.dateInterval(of: component, for: now) else { return 0 }
        return entries.count { interval.contains($0.date) }
    }

    // MARK: Activity chart

    func bars(for period: StatsPeriod) -> [Bar] {
        let today = calendar.startOfDay(for: now)
        switch period {
        case .today:
            var perHour = [Int](repeating: 0, count: 24)
            for entry in entries where calendar.isDate(entry.date, inSameDayAs: now) {
                perHour[calendar.component(.hour, from: entry.date)] += 1
            }
            return (0..<24).compactMap { hour in
                calendar.date(bySettingHour: hour, minute: 0, second: 0, of: today)
                    .map { Bar(start: $0, count: perHour[hour]) }
            }
        case .week, .month:
            let days = period == .week ? 7 : 30
            return (0..<days).reversed().compactMap { back in
                calendar.date(byAdding: .day, value: -back, to: today)
                    .map { Bar(start: $0, count: perDay[$0] ?? 0) }
            }
        }
    }

    // MARK: Year heatmap

    /// The calendar years with translations, oldest first.
    var years: [Int] {
        Set(perDay.keys.map { calendar.component(.year, from: $0) }).sorted()
    }

    /// Days as columns of weeks, each with 7 days from the calendar's first
    /// weekday. Without a year, the past year: 53 weeks ending this week.
    /// With one, that calendar year, from the week of January 1 to the week
    /// of December 31. Days outside it, or after today, are nil.
    func heatmap(year: Int? = nil) -> [[Day?]] {
        let today = calendar.startOfDay(for: now)
        let first: Date
        let last: Date
        if let year {
            guard let january = calendar.date(from: DateComponents(year: year, month: 1, day: 1)),
                  let nextJanuary = calendar.date(from: DateComponents(year: year + 1, month: 1, day: 1)),
                  let december = calendar.date(byAdding: .day, value: -1, to: nextJanuary),
                  let start = calendar.dateInterval(of: .weekOfYear, for: january)?.start
            else { return [] }
            first = start
            last = min(december, today)
            guard first <= last else { return [] }
        } else {
            guard let thisWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start,
                  let start = calendar.date(byAdding: .weekOfYear, value: -52, to: thisWeek)
            else { return [] }
            first = start
            last = today
        }
        var weeks: [[Day?]] = []
        var weekStart = first
        while weekStart <= last {
            weeks.append((0..<7).map { weekday in
                guard let date = calendar.date(byAdding: .day, value: weekday, to: weekStart),
                      date <= last,
                      year.map({ calendar.component(.year, from: date) == $0 }) ?? true
                else { return nil }
                return Day(date: date, count: perDay[date] ?? 0)
            })
            guard let next = calendar.date(byAdding: .day, value: 7, to: weekStart) else { break }
            weekStart = next
        }
        return weeks
    }

    /// Where each month starts in a heatmap: the column holding its 1st day.
    static func monthStarts(in weeks: [[Day?]], calendar: Calendar) -> [(column: Int, month: Date)] {
        weeks.enumerated().compactMap { column, days in
            days.compactMap { $0 }
                .first { calendar.component(.day, from: $0.date) == 1 }
                .map { (column, $0.date) }
        }
    }

    /// 0 for a day without translations, then 1 to 4, relative to the busiest day.
    func level(of count: Int) -> Int {
        guard count > 0, let busiest = perDay.values.max() else { return 0 }
        return max(1, Int((Double(count) / Double(busiest) * 4).rounded(.up)))
    }

    // MARK: Fun facts

    /// Days in a row with at least one translation, up to today. A streak
    /// isn't broken until the day ends, so it can end yesterday.
    var currentStreak: Int {
        var day = calendar.startOfDay(for: now)
        if perDay[day] == nil, let yesterday = calendar.date(byAdding: .day, value: -1, to: day) {
            day = yesterday
        }
        var streak = 0
        while perDay[day] != nil {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return streak
    }

    var longestStreak: Int {
        var longest = 0
        var current = 0
        var previous: Date?
        for day in perDay.keys.sorted() {
            if let previous, calendar.date(byAdding: .day, value: 1, to: previous) == day {
                current += 1
            } else {
                current = 1
            }
            longest = max(longest, current)
            previous = day
        }
        return longest
    }

    /// The hour of the day with the most translations (the earliest on a tie).
    var busiestHour: Int? {
        guard !entries.isEmpty else { return nil }
        var perHour = [Int](repeating: 0, count: 24)
        for entry in entries {
            perHour[calendar.component(.hour, from: entry.date)] += 1
        }
        return perHour.indices.max { a, b in perHour[a] < perHour[b] || (perHour[a] == perHour[b] && a > b) }
    }

    var textAmount: TextAmount {
        let characters = characters
        if characters >= Self.charactersPerNovel {
            return .novels(characters / Self.charactersPerNovel)
        }
        if characters >= Self.charactersPerPage {
            return .pages(characters / Self.charactersPerPage)
        }
        return .lessThanAPage
    }

    // MARK: Languages

    /// The most used language pairs, then "Other" for the rest, so the chart
    /// never has more colors than it can tell apart.
    func languagePairs(limit: Int = 4) -> [LanguagePair] {
        struct Key: Hashable {
            let source: String?
            let target: String
        }
        // One key per language as it's named: "en-US" and "en" together,
        // "pt-BR" and "pt-PT" together, but Simplified ("zh") and Traditional
        // ("zh-TW") Chinese apart, as their names are.
        func key(_ identifier: String) -> String {
            LanguageDetection.identifier(of: Locale.Language(identifier: identifier))
        }
        let counts = entries.reduce(into: [Key: Int]()) { counts, entry in
            counts[Key(source: entry.source.map(key), target: key(entry.target)), default: 0] += 1
        }
        let sorted = counts.sorted { a, b in
            a.value != b.value ? a.value > b.value : "\(a.key.source ?? "")\(a.key.target)" < "\(b.key.source ?? "")\(b.key.target)"
        }
        var pairs = sorted.prefix(limit).map { LanguagePair(source: $0.key.source, target: $0.key.target, count: $0.value) }
        let others = sorted.dropFirst(limit).reduce(0) { $0 + $1.value }
        if others > 0 {
            pairs.append(LanguagePair(source: nil, target: nil, count: others))
        }
        return pairs
    }
}
