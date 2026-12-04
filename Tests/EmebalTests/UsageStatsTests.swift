import Foundation
import Testing
@testable import Emebal

@Suite("UsageStats")
struct UsageStatsTests {
    /// Fixed calendar and "now" (Wednesday 2026-11-18, 15:30 UTC), so the
    /// results don't depend on the Mac running the tests.
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2 // Monday
        return calendar
    }()

    static func date(_ day: Int, _ hour: Int = 12, month: Int = 11) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    static let now = date(18, 15)

    static func entry(
        _ date: Date, _ source: String? = "ja", _ target: String = "en", characters: Int = 10
    ) -> UsageEntry {
        UsageEntry(date: date, source: source, target: target, characters: characters, trigger: .shortcut)
    }

    static func stats(_ entries: [UsageEntry]) -> UsageStats {
        UsageStats(entries: entries, now: now, calendar: calendar)
    }

    @Test("Counts today, this week, this month and all time")
    func totals() {
        let stats = Self.stats([
            Self.entry(Self.date(18, 9)), Self.entry(Self.date(18, 14)), // today
            Self.entry(Self.date(16)), // Monday, this week
            Self.entry(Self.date(15)), // Sunday, last week
            Self.entry(Self.date(2)), // this month
            Self.entry(Self.date(30, month: 10)), // last month
        ])
        #expect(stats.today == 2)
        #expect(stats.thisWeek == 3)
        #expect(stats.thisMonth == 5)
        #expect(stats.total == 6)
        #expect(stats.firstDate == Self.date(30, month: 10))
    }

    @Test("Activity bars: 24 hours today, then one bar per day ending today")
    func bars() {
        let stats = Self.stats([
            Self.entry(Self.date(18, 9)), Self.entry(Self.date(18, 9)),
            Self.entry(Self.date(17)), Self.entry(Self.date(1)),
        ])
        let today = stats.bars(for: .today)
        #expect(today.count == 24)
        #expect(today[9].count == 2)
        #expect(today.map(\.count).reduce(0, +) == 2)

        let week = stats.bars(for: .week)
        #expect(week.count == 7)
        #expect(week.last?.start == Self.calendar.startOfDay(for: Self.now))
        #expect(week.map(\.count) == [0, 0, 0, 0, 0, 1, 2])

        let month = stats.bars(for: .month)
        #expect(month.count == 30)
        // The 1st is 17 days back: all four are in.
        #expect(month.map(\.count).reduce(0, +) == 4)
        #expect(Self.stats([Self.entry(Self.date(19, month: 10))]).bars(for: .month).allSatisfy { $0.count == 0 })
    }

    @Test("The heatmap covers a year of weeks and stops at today")
    func heatmap() {
        let stats = Self.stats([Self.entry(Self.date(18)), Self.entry(Self.date(18)), Self.entry(Self.date(16))])
        let weeks = stats.heatmap()
        #expect(weeks.count == 53)
        #expect(weeks.allSatisfy { $0.count == 7 })
        // This week starts on Monday the 16th: Wednesday the 18th is the
        // third day, and the days after it haven't happened yet.
        let thisWeek = weeks[52]
        #expect(thisWeek[0]?.count == 1)
        #expect(thisWeek[2]?.count == 2)
        #expect(thisWeek[3] == nil)
        #expect(stats.level(of: 0) == 0)
        #expect(stats.level(of: 1) == 2)
        #expect(stats.level(of: 2) == 4)
    }

    @Test("A calendar year runs from the week of January 1 to the week of December 31")
    func calendarYear() throws {
        let stats = Self.stats([Self.entry(Self.calendar.date(from: DateComponents(year: 2025, month: 6, day: 1))!), Self.entry(Self.date(18))])
        #expect(stats.years == [2025, 2026])

        // 2025 starts on a Wednesday and ends on a Wednesday.
        let weeks = stats.heatmap(year: 2025)
        #expect(weeks.count == 53)
        #expect(weeks[0][0] == nil && weeks[0][1] == nil)
        let january = try #require(weeks[0][2])
        #expect(Self.calendar.dateComponents([.year, .month, .day], from: january.date) == DateComponents(year: 2025, month: 1, day: 1))
        #expect(weeks[52][2] != nil)
        #expect(weeks[52][3] == nil) // January 1, 2026: next year

        // The current year stops at today.
        let thisYear = stats.heatmap(year: 2026)
        let lastDay = try #require(thisYear.last?.compactMap { $0 }.last)
        #expect(lastDay.date == Self.calendar.startOfDay(for: Self.now))
        #expect(lastDay.count == 1)

        #expect(stats.heatmap(year: 2027).isEmpty)
    }

    @Test("Month labels go over the week holding each month's 1st")
    func monthStarts() {
        let weeks = Self.stats([]).heatmap(year: 2025)
        let starts = UsageStats.monthStarts(in: weeks, calendar: Self.calendar)
        #expect(starts.count == 12)
        #expect(starts.first?.column == 0) // January 1
        #expect(starts.map { Self.calendar.component(.month, from: $0.month) } == Array(1...12))
        // The past year: 53 weeks, so 12 or 13 month starts.
        #expect((12...13).contains(UsageStats.monthStarts(in: Self.stats([]).heatmap(), calendar: Self.calendar).count))
    }

    @Test("A streak counts days in a row, and isn't broken before today ends")
    func streaks() {
        // The 17th, 16th and 15th, but not yet today: the streak still holds.
        let ongoing = Self.stats([Self.entry(Self.date(17)), Self.entry(Self.date(16)), Self.entry(Self.date(15))])
        #expect(ongoing.currentStreak == 3)

        // A gap on the 16th; the 10th to the 13th is the longest run.
        let broken = Self.stats([
            Self.entry(Self.date(18)), Self.entry(Self.date(17)),
            Self.entry(Self.date(13)), Self.entry(Self.date(12)), Self.entry(Self.date(11)), Self.entry(Self.date(10)),
        ])
        #expect(broken.currentStreak == 2)
        #expect(broken.longestStreak == 4)

        // Nothing since the 15th: the streak is over.
        #expect(Self.stats([Self.entry(Self.date(15))]).currentStreak == 0)
    }

    @Test("The busiest hour is the one with the most translations, the earliest on a tie")
    func busiestHour() {
        #expect(Self.stats([]).busiestHour == nil)
        let stats = Self.stats([
            Self.entry(Self.date(18, 10)), Self.entry(Self.date(17, 10)),
            Self.entry(Self.date(16, 8)), Self.entry(Self.date(15, 8)),
            Self.entry(Self.date(14, 22)),
        ])
        #expect(stats.busiestHour == 8)
    }

    @Test("Characters become pages, then novels")
    func textAmount() {
        #expect(Self.stats([Self.entry(Self.now, characters: 500)]).textAmount == .lessThanAPage)
        #expect(Self.stats([Self.entry(Self.now, characters: 4_000)]).textAmount == .pages(2))
        #expect(Self.stats([Self.entry(Self.now, characters: 1_200_000)]).textAmount == .novels(2))
    }

    @Test("Shows the top language pairs, and groups the rest as Other")
    func languagePairs() {
        let entries = [
            Self.entry(Self.now, "ja", "en"), Self.entry(Self.now, "ja", "en"), Self.entry(Self.now, "ja", "en"),
            Self.entry(Self.now, "fr", "en"), Self.entry(Self.now, "fr", "en"),
            Self.entry(Self.now, nil, "en"),
            Self.entry(Self.now, "en", "ja"),
            Self.entry(Self.now, "de", "en"),
            Self.entry(Self.now, "es", "en"),
        ]
        let pairs = Self.stats(entries).languagePairs(limit: 2)
        #expect(pairs.map(\.count) == [3, 2, 4])
        #expect(pairs[0].source == "ja" && pairs[0].target == "en")
        #expect(pairs[1].source == "fr")
        #expect(pairs[2].isOther)
        #expect(Self.stats(Array(entries.prefix(5))).languagePairs(limit: 2).count == 2)
    }

    @Test("Counts variants of a language together, but not different scripts")
    func languageVariants() {
        let entries = [
            Self.entry(Self.now, "zh", "en"), Self.entry(Self.now, "zh-Hans", "en"),
            Self.entry(Self.now, "zh-TW", "en"), Self.entry(Self.now, "zh-Hant", "en"), Self.entry(Self.now, "zh-Hant-HK", "en"),
            Self.entry(Self.now, "pt-BR", "en-US"), Self.entry(Self.now, "pt-PT", "en"),
        ]
        let pairs = Self.stats(entries).languagePairs(limit: 10)
        #expect(pairs.map(\.count) == [3, 2, 2])
        #expect(Set(pairs.map(\.source)) == ["zh-Hant", "zh-Hans", "pt"])
        #expect(pairs.allSatisfy { $0.target == "en" })
    }

    @Test("Doesn't count text already in the target language")
    func sameLanguage() {
        let entries = [
            Self.entry(Self.now, "en", "en"), Self.entry(Self.now, "en-GB", "en"),
            Self.entry(Self.now, "zh-Hant", "zh-Hans"), Self.entry(Self.now, "ja", "en"),
        ]
        let stats = Self.stats(entries)
        #expect(stats.total == 2)
        #expect(stats.languagePairs(limit: 10).map(\.source) == ["ja", "zh-Hant"])
    }

    @Test("Never gives two language pairs the same name")
    func distinctNames() {
        let sources = ["zh", "zh-TW", "zh-HK", "zh-Hans", "en", "en-GB", "pt-BR", "pt-PT", "sr", "sr-Latn", "ja", "ko", "fr-CA", "fr"]
        let entries = sources.map { Self.entry(Self.now, $0, "en") }
        let pairs = Self.stats(entries).languagePairs(limit: 100)
        let names = pairs.map(\.name)
        #expect(Set(names).count == names.count, "\(names)")
    }
}

@MainActor
@Suite("UsageLog")
struct UsageLogTests {
    static func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory
            .appending(path: "emebal-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
            .appending(path: "usage.json")
    }

    @Test("Saves entries and reads them back, without the text")
    func roundTrip() throws {
        let file = Self.temporaryFile()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }

        let log = UsageLog(fileURL: file)
        let entry = UsageEntry(
            text: "東京に行きたいです",
            source: Locale.Language(identifier: "ja"),
            target: TargetLanguage(id: "en"),
            trigger: .menu,
            date: Date(timeIntervalSince1970: 1_800_000_000)
        )
        log.record(entry)
        #expect(entry.characters == 9)
        #expect(entry.source == "ja")

        #expect(UsageLog(fileURL: file).entries == [entry])
        let saved = try String(contentsOf: file, encoding: .utf8)
        #expect(!saved.contains("東京"))
    }

    @Test("Clearing removes everything, on disk too")
    func clear() {
        let file = Self.temporaryFile()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }

        let log = UsageLog(fileURL: file)
        log.record(UsageEntry(date: .now, source: nil, target: "en", characters: 3, trigger: .shortcut))
        log.clear()
        #expect(log.entries.isEmpty)
        #expect(UsageLog(fileURL: file).entries.isEmpty)
    }

    @Test("A missing or damaged file starts an empty log")
    func damagedFile() throws {
        let file = Self.temporaryFile()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        #expect(UsageLog(fileURL: file).entries.isEmpty)

        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: file)
        #expect(UsageLog(fileURL: file).entries.isEmpty)
    }
}
