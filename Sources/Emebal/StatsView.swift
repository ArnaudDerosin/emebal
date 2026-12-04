import AppKit
import Charts
import SwiftUI

/// The statistics window, opened by clicking the version number in the menu:
/// a small Easter egg.
@MainActor
final class StatsWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    /// On until the user moves the window: SwiftUI gives the window its size
    /// only after it's on screen, so it's centered again whenever it changes.
    private var keepsCentered = true

    func show() {
        if window == nil {
            let window = NSWindow(
                contentRect: .zero,
                styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.title = String(localized: "Translation Stats")
            // The heading in the window says it already; the title stays for
            // Mission Control and VoiceOver.
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            // Like the translation panel and Compose: the header has its own
            // close button (✕, or Esc).
            for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                window.standardWindowButton(button)?.isHidden = true
            }
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            // With a full-size content view, the frame includes the title bar
            // but the layout rect doesn't, so the difference is its height.
            window.setContentSize(NSSize(width: 400, height: 300))
            let titlebarHeight = window.frame.height - window.contentLayoutRect.height
            let hosting = NSHostingView(rootView: StatsView(log: .shared, titlebarHeight: titlebarHeight))
            hosting.sizingOptions = [.preferredContentSize]
            window.contentView = hosting
            window.delegate = self
            self.window = window
            keepsCentered = true
            window.centerOnScreenUnderMouse()
        } else if let window, let screen = window.screen {
            // Opened again: stay where the user left it, but fully on screen.
            window.setFrameOrigin(TranslationPanel.origin(keeping: window.frame, inside: screen.visibleFrame))
        }
        // Emebal is a menu-bar app: it must become active for its window to
        // come to the front.
        NSApplication.shared.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    /// Sent only when the user starts dragging the window: from then on,
    /// their place wins.
    func windowWillMove(_ notification: Notification) {
        keepsCentered = false
    }

    /// The window grows down from its top-left corner when SwiftUI sizes it,
    /// which can push it past the bottom of the screen: place it again.
    func windowDidResize(_ notification: Notification) {
        guard let window else { return }
        if keepsCentered {
            window.centerOnScreenUnderMouse()
        } else if let screen = window.screen {
            window.setFrameOrigin(TranslationPanel.origin(keeping: window.frame, inside: screen.visibleFrame))
        }
    }
}

/// Language pairs, in a fixed order, around Emebal's clay: clay, blue,
/// terracotta and teal, each neighbor clearly different. Checked to stay
/// distinct for color-blind readers, and against the cards, in light and dark
/// mode (dark steps are lighter).
/// "Other" is gray.
private let languageColors: [(light: UInt32, dark: UInt32)] = [
    (0xB07A30, 0xC08A45), // clay
    (0x2F6BD0, 0x5A8FE6), // blue
    (0xD94F2B, 0xE8673F), // terracotta
    (0x0E8C7C, 0x34AE9F), // teal
]

/// The clay of the activity bars and the heatmap: the first language color.
private let chartClay = color(languageColors[0])

private func color(_ pair: (light: UInt32, dark: UInt32)) -> Color {
    func ns(_ hex: UInt32) -> NSColor {
        NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
    return Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? ns(pair.dark) : ns(pair.light)
    })
}

struct StatsView: View {
    let log: UsageLog
    /// The header is drawn inside the hidden title bar, as in the other windows.
    var titlebarHeight: CGFloat = 0
    @State private var period: StatsPeriod = .week
    /// Off until the window appears, so the numbers count up and the bars grow.
    @State private var hasAppeared = false
    @State private var isConfirmingClear = false
    /// The year shown in the heatmap, or nil for the past year.
    @State private var heatmapYear: Int?

    /// `hasAppeared` starts on for previews and renders, which don't animate.
    init(log: UsageLog, titlebarHeight: CGFloat = 0, hasAppeared: Bool = false) {
        self.log = log
        self.titlebarHeight = titlebarHeight
        _hasAppeared = State(initialValue: hasAppeared)
    }

    private var stats: UsageStats { UsageStats(entries: log.entries) }

    var body: some View {
        let stats = stats
        VStack(alignment: .leading, spacing: 14) {
            header(stats)
            if stats.isEmpty {
                emptyState
            } else {
                totals(stats)
                Card(Text("Activity")) {
                    ActivityChart(stats: stats, period: period, hasAppeared: hasAppeared)
                } accessory: {
                    // On the title's right, like the year switch below.
                    Picker("Period", selection: $period.animation(.smooth)) {
                        Text("Today").tag(StatsPeriod.today)
                        Text("7 Days").tag(StatsPeriod.week)
                        Text("30 Days").tag(StatsPeriod.month)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                    .fixedSize()
                }
                Card(heatmapYear.map { Text(verbatim: String($0)) } ?? Text("Past Year")) {
                    YearHeatmap(stats: stats, year: heatmapYear)
                } accessory: {
                    // Only once there's more than one year to look at.
                    if stats.years.count > 1 {
                        Picker("Year", selection: $heatmapYear) {
                            Text("Past Year").tag(Int?.none)
                            ForEach(stats.years, id: \.self) { year in
                                Text(verbatim: String(year)).tag(Int?.some(year))
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .controlSize(.small)
                        .fixedSize()
                    }
                }
                HStack(alignment: .top, spacing: 14) {
                    Card("Languages") {
                        LanguagesChart(pairs: stats.languagePairs(), total: stats.total)
                    }
                    Card("Fun Facts") {
                        FunFacts(stats: stats)
                    }
                    .frame(width: 230)
                }
                // Both cards as tall as the taller one.
                .fixedSize(horizontal: false, vertical: true)
                footer
            }
        }
        .padding([.horizontal, .bottom], 16)
        // 12 points from the top of the window, like the translation panel and
        // Compose. The window's size still counts the title bar, so only the
        // content moves.
        .padding(.top, 12 - titlebarHeight)
        .frame(width: 680)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            withAnimation(.smooth(duration: 0.8)) { hasAppeared = true }
        }
        .onDisappear { hasAppeared = false }
    }

    private func header(_ stats: UsageStats) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Translation Stats")
                    .font(.title2.weight(.bold))
                if let first = stats.firstDate {
                    Text("Since \(first, format: .dateTime.day().month(.wide).year())")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            CloseButton { NSApplication.shared.keyWindow?.close() }
        }
    }

    private func totals(_ stats: UsageStats) -> some View {
        HStack(spacing: 10) {
            StatTile("Today", value: stats.today, hasAppeared: hasAppeared)
            StatTile("This Week", value: stats.thisWeek, hasAppeared: hasAppeared)
            StatTile("This Month", value: stats.thisMonth, hasAppeared: hasAppeared)
            StatTile("All Time", value: stats.total, hasAppeared: hasAppeared)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("No translations yet")
                .font(.headline)
            Text("Select some text, press ⌘C C, then come back here.")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 50)
    }

    private var footer: some View {
        HStack {
            Label("Only the number of translations and their languages are saved, on this Mac. Your text is never saved.", systemImage: "lock.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Clear Statistics…") { isConfirmingClear = true }
                .controlSize(.small)
                .confirmationDialog(
                    "Clear all statistics?",
                    isPresented: $isConfirmingClear
                ) {
                    Button("Clear Statistics", role: .destructive) { log.clear() }
                } message: {
                    Text("This can't be undone.")
                }
        }
    }
}

/// A rounded panel with a small title, holding one chart.
private struct Card<Content: View, Accessory: View>: View {
    let title: Text
    @ViewBuilder let content: () -> Content
    /// Shown on the right of the title, like a switch.
    @ViewBuilder let accessory: () -> Accessory

    init(
        _ title: Text,
        @ViewBuilder content: @escaping () -> Content,
        @ViewBuilder accessory: @escaping () -> Accessory
    ) {
        self.title = title
        self.content = content
        self.accessory = accessory
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                title
                    .font(.headline)
                Spacer()
                accessory()
            }
            // As tall with a switch as without, so every card's content
            // starts the same distance below its title.
            .frame(minHeight: 22)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.quinary, in: RoundedRectangle(cornerRadius: 12))
    }
}

extension Card where Accessory == EmptyView {
    init(_ title: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) {
        self.init(Text(title), content: content, accessory: { EmptyView() })
    }
}

/// A big number with its label, counting up when the window opens.
private struct StatTile: View {
    let title: LocalizedStringKey
    let value: Int
    let hasAppeared: Bool

    init(_ title: LocalizedStringKey, value: Int, hasAppeared: Bool) {
        self.title = title
        self.value = value
        self.hasAppeared = hasAppeared
    }

    var body: some View {
        let shown = hasAppeared ? value : 0
        VStack(alignment: .leading, spacing: 2) {
            Text(shown, format: .number)
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .contentTransition(.numericText(value: Double(shown)))
                .monospacedDigit()
            Text(title)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quinary, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

private struct ActivityChart: View {
    let stats: UsageStats
    let period: StatsPeriod
    let hasAppeared: Bool
    @State private var selected: Date?

    var body: some View {
        let bars = stats.bars(for: period)
        VStack(alignment: .leading, spacing: 10) {
            let shown = selectedBar(in: bars)
            Chart {
                ForEach(bars) { bar in
                    BarMark(
                        x: .value("Time", bar.start, unit: period.barUnit),
                        y: .value("Translations", hasAppeared ? bar.count : 0),
                        width: .ratio(0.6)
                    )
                    .foregroundStyle(chartClay.opacity(shown == nil || shown == bar ? 1 : 0.4))
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
                }

                // An invisible point at the tallest bar's final height, there
                // from the start: the scale stays put while the bars grow from
                // the bottom. (With every bar at 0, the chart would center its
                // scale on 0, and the bars would seem to grow from the middle.)
                if let tallest = bars.map(\.count).max(), tallest > 0 {
                    PointMark(
                        x: .value("Time", bars[0].start, unit: period.barUnit),
                        y: .value("Translations", tallest)
                    )
                    .symbolSize(0)
                    .opacity(0)
                    .accessibilityHidden(true)
                }

                // An invisible point on top of the hovered bar, centered on
                // it, so the tooltip sits just above that bar. After all the
                // bars, so none is drawn over the tooltip. Above a tall bar,
                // the tooltip goes past the chart's top rather than over it.
                if let shown {
                    PointMark(
                        x: .value("Time", shown.start, unit: period.barUnit),
                        y: .value("Translations", shown.count)
                    )
                    .symbolSize(0)
                    .annotation(
                        position: .top,
                        spacing: 6,
                        overflowResolution: .init(x: .fit(to: .chart), y: .disabled)
                    ) {
                        BarTooltip(bar: shown, period: period)
                    }
                }
            }
            .chartXSelection(value: $selected)
            .chartXAxis { xAxis }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine().foregroundStyle(.quaternary)
                    AxisValueLabel()
                }
            }
            .frame(height: 150)
            // The top value label reaches above the chart: room for it, so
            // the gap under the title matches the other cards.
            .padding(.top, 6)
        }
    }

    /// The bar under the pointer.
    private func selectedBar(in bars: [UsageStats.Bar]) -> UsageStats.Bar? {
        guard let selected else { return nil }
        let calendar = stats.calendar
        return bars.first { calendar.isDate($0.start, equalTo: selected, toGranularity: period.barUnit) }
    }

    @AxisContentBuilder
    private var xAxis: some AxisContent {
        switch period {
        case .today:
            AxisMarks(values: .stride(by: .hour, count: 6)) { _ in
                AxisValueLabel(format: .dateTime.hour())
            }
        case .week:
            AxisMarks(values: .stride(by: .day)) { _ in
                AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
            }
        case .month:
            AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
            }
        }
    }
}

private struct BarTooltip: View {
    let bar: UsageStats.Bar
    let period: StatsPeriod

    var body: some View {
        ChartTooltip {
            Text("^[\(bar.count) translation](inflect: true)")
        } detail: {
            if period == .today {
                Text(bar.start, format: .dateTime.hour().minute())
            } else {
                Text(bar.start, format: .dateTime.weekday(.wide).day().month())
            }
        }
    }
}

/// The small box that appears over a chart under the pointer.
private struct ChartTooltip<Title: View, Detail: View>: View {
    @ViewBuilder let title: () -> Title
    @ViewBuilder let detail: () -> Detail

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            title()
                .font(.callout.weight(.semibold))
            detail()
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
        .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
        .fixedSize()
        .allowsHitTesting(false)
    }
}

/// Places a tooltip so its bottom center sits just above `point`, moved
/// sideways when needed to stay within `0...width`. Use in a top-leading
/// overlay. The tooltip is measured first, so it never shows misplaced.
private struct TooltipPosition: ViewModifier {
    let point: CGPoint
    let width: CGFloat
    @State private var size: CGSize?

    func body(content: Content) -> some View {
        let measured = size ?? .zero
        let x = min(max(point.x - measured.width / 2, 0), max(width - measured.width, 0))
        content
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .offset(x: x, y: point.y - measured.height - 6)
            .opacity(size == nil ? 0 : 1)
    }
}

extension View {
    fileprivate func tooltipPosition(above point: CGPoint, within width: CGFloat) -> some View {
        modifier(TooltipPosition(point: point, width: width))
    }
}

/// One square per day, darker on busier days, like a contribution graph.
private struct YearHeatmap: View {
    let stats: UsageStats
    /// Nil for the past year.
    let year: Int?
    private let cell: CGFloat = 9
    /// A calendar year can span 54 weeks: they must fit in the card.
    private let gap: CGFloat = 2.25
    /// The week and weekday under the pointer.
    @State private var hovered: (week: Int, weekday: Int)?

    var body: some View {
        let weeks = stats.heatmap(year: year)
        let step = cell + gap
        let width = max(CGFloat(weeks.count) * step - gap, 0)
        let hoveredDay = hovered.flatMap { weeks.indices.contains($0.week) ? weeks[$0.week][$0.weekday] : nil }
        VStack(alignment: .trailing, spacing: 8) {
            // Each month's short name, over the week where it starts.
            ZStack(alignment: .topLeading) {
                ForEach(UsageStats.monthStarts(in: weeks, calendar: stats.calendar), id: \.column) { start in
                    Text(start.month, format: .dateTime.month(.abbreviated))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize()
                        .offset(x: min(CGFloat(start.column) * step, width - 22))
                }
            }
            .frame(width: width, height: 12, alignment: .topLeading)
            .accessibilityHidden(true)

            HStack(alignment: .top, spacing: gap) {
                ForEach(weeks.indices, id: \.self) { week in
                    VStack(spacing: gap) {
                        ForEach(0..<7, id: \.self) { weekday in
                            if let day = weeks[week][weekday] {
                                square(level: stats.level(of: day.count))
                                    .overlay {
                                        if day == hoveredDay {
                                            RoundedRectangle(cornerRadius: 2)
                                                .strokeBorder(.primary.opacity(0.6), lineWidth: 1)
                                        }
                                    }
                                    .accessibilityLabel(Text("^[\(day.count) translation](inflect: true)"))
                                    .accessibilityValue(Text(day.date, format: .dateTime.weekday(.wide).day().month()))
                            } else {
                                Color.clear.frame(width: cell, height: cell)
                            }
                        }
                    }
                }
            }
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    let week = Int(location.x / step)
                    let weekday = Int(location.y / step)
                    hovered = weeks.indices.contains(week) && (0..<7).contains(weekday) ? (week, weekday) : nil
                case .ended:
                    hovered = nil
                }
            }
            .overlay(alignment: .topLeading) {
                if let hovered, let day = hoveredDay {
                    ChartTooltip {
                        Text("^[\(day.count) translation](inflect: true)")
                    } detail: {
                        Text(day.date, format: .dateTime.weekday(.wide).day().month().year())
                    }
                    .tooltipPosition(
                        above: CGPoint(x: CGFloat(hovered.week) * step + cell / 2, y: CGFloat(hovered.weekday) * step),
                        within: width
                    )
                }
            }
            HStack(spacing: gap) {
                Text("Less")
                ForEach(0..<5, id: \.self) { square(level: $0) }
                Text("More")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private func square(level: Int) -> some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(level == 0 ? AnyShapeStyle(.quaternary) : AnyShapeStyle(chartClay.opacity([0, 0.3, 0.55, 0.8, 1][level])))
            .frame(width: cell, height: cell)
    }
}

private struct LanguagesChart: View {
    let pairs: [UsageStats.LanguagePair]
    let total: Int
    private let size: CGFloat = 120
    private let innerRatio: CGFloat = 0.62
    @State private var hovered: UsageStats.LanguagePair?

    var body: some View {
        HStack(spacing: 16) {
            Chart(pairs) { pair in
                SectorMark(
                    angle: .value("Translations", Double(weight(of: pair))),
                    innerRadius: .ratio(innerRatio),
                    angularInset: 1.5
                )
                .cornerRadius(3)
                .foregroundStyle(colorOf(pair).opacity(hovered == nil || hovered == pair ? 1 : 0.4))
                .accessibilityLabel(pair.name)
            }
            .frame(width: size, height: size)
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    withAnimation(.easeOut(duration: 0.15)) { hovered = pair(at: location) }
                case .ended:
                    withAnimation(.easeOut(duration: 0.15)) { hovered = nil }
                }
            }
            // In the ring's hole, so nothing covers the ring: the hovered
            // pair's count and share (its legend row stays bright), or the total.
            .overlay {
                VStack(spacing: 0) {
                    Text(hovered?.count ?? total, format: .number)
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                        .contentTransition(.numericText(value: Double(hovered?.count ?? total)))
                    if let hovered {
                        Text(share(of: hovered.count))
                    } else {
                        Text("Total")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: size * innerRatio - 8)
                .allowsHitTesting(false)
            }

            // The legend, with each pair's share: the colors are never the
            // only way to tell the pairs apart.
            VStack(alignment: .leading, spacing: 6) {
                ForEach(pairs) { pair in
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(colorOf(pair))
                            .frame(width: 10, height: 10)
                        Text(pair.name)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Text(share(of: pair.count))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .font(.callout)
                    .opacity(hovered == nil || hovered == pair ? 1 : 0.45)
                    // Pointing at a row highlights its pair, as on the ring.
                    .contentShape(Rectangle())
                    .onHover { isHovering in
                        withAnimation(.easeOut(duration: 0.15)) {
                            if isHovering {
                                hovered = pair
                            } else if hovered == pair {
                                hovered = nil
                            }
                        }
                    }
                }
            }
        }
        // Centered in the card, which is as tall as Fun Facts next to it.
        .frame(maxHeight: .infinity)
    }

    /// The pair under the pointer, from its angle around the ring (starting
    /// at the top, clockwise, like the chart); nil in the hole or outside.
    private func pair(at point: CGPoint) -> UsageStats.LanguagePair? {
        let radius = size / 2
        let dx = point.x - radius
        let dy = point.y - radius
        let distance = (dx * dx + dy * dy).squareRoot()
        guard distance >= radius * innerRatio, distance <= radius, total > 0 else { return nil }
        var angle = atan2(dx, -dy)
        if angle < 0 { angle += 2 * .pi }
        let position = angle / (2 * .pi) * pairs.reduce(0) { $0 + weight(of: $1) }
        var end: CGFloat = 0
        for pair in pairs {
            end += weight(of: pair)
            if position < end { return pair }
        }
        return pairs.last
    }

    /// "98%", or "<1%" for a pair used but less than 0.5% of the time, which
    /// would round to a puzzling 0%.
    private func share(of count: Int) -> String {
        let fraction = Double(count) / Double(max(total, 1))
        let format = FloatingPointFormatStyle<Double>.Percent().precision(.fractionLength(0))
        if count > 0 && fraction < 0.005 {
            return String(localized: "<\(0.01.formatted(format))")
        }
        return fraction.formatted(format)
    }

    /// A pair's size on the ring: its count, but at least 3% of the ring, so
    /// a pair used once still shows (and can be pointed at) next to one used
    /// hundreds of times. The percentages shown stay the real ones.
    private func weight(of pair: UsageStats.LanguagePair) -> CGFloat {
        // Small languages get a slice wide enough to see their color.
        max(CGFloat(pair.count), CGFloat(total) * 0.05)
    }

    private func colorOf(_ pair: UsageStats.LanguagePair) -> Color {
        guard !pair.isOther, let index = pairs.firstIndex(of: pair), index < languageColors.count else {
            return .gray
        }
        return color(languageColors[index])
    }
}

private struct FunFacts: View {
    let stats: UsageStats

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Fact(icon: "flame.fill", tint: color(languageColors[2]), title: "Streak") {
                Text("^[\(stats.currentStreak) day](inflect: true)")
            } detail: {
                Text("Longest: ^[\(stats.longestStreak) day](inflect: true)")
            }
            if let hour = stats.busiestHour,
               let time = stats.calendar.date(bySettingHour: hour, minute: 0, second: 0, of: stats.now) {
                Fact(icon: "clock.fill", tint: color(languageColors[1]), title: "Busiest Hour") {
                    Text(time, format: .dateTime.hour().minute())
                } detail: {
                    Text("When you translate the most")
                }
            }
            Fact(icon: "book.closed.fill", tint: chartClay, title: "Characters Translated") {
                Text(stats.characters, format: .number)
            } detail: {
                switch stats.textAmount {
                case .lessThanAPage: Text("Less than a page so far")
                case .pages(let pages): Text("About ^[\(pages) page](inflect: true)")
                case .novels(let novels): Text("About ^[\(novels) novel](inflect: true)")
                }
            }
        }
    }
}

private struct Fact<Value: View, Detail: View>: View {
    let icon: String
    let tint: Color
    let title: LocalizedStringKey
    @ViewBuilder let value: () -> Value
    @ViewBuilder let detail: () -> Detail

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            // On a soft disc of its own color, like a stamp in the clay.
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(tint.opacity(0.16), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                value()
                    .font(.title3.weight(.semibold))
                detail()
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
