import AppKit
import ScreenCaptureKit
import SwiftUI
import Translation

/// Translate Screen Area: freezes the screen, lets the user select an area,
/// then draws the translation over the text, in place, like a camera
/// translation app. The screen stays live, dimmed while selecting (a meeting
/// goes on): the area's picture is taken when the drag ends, and the
/// translation stays what was there then. Its ✕, or Esc, selects the next area;
/// Esc while selecting closes everything.
@MainActor
final class ScreenTranslator {
    /// One per screen: the area can be selected on any of them.
    private var selectionWindows: [NSWindow] = []
    private var overlay: NSPanel?
    private var overlayModel: ScreenTranslationModel?
    private var toolbar: NSPanel?

    func start() {
        close()
        // Asked right away, while the click on the menu still counts: macOS
        // only shows Emebal's crosshair pointer while Emebal is the active
        // app. Esc works either way (the selection is a non-activating panel).
        activateKeepingWindowOrder()
        let mouse = NSEvent.mouseLocation
        let screens = NSScreen.screens.compactMap { screen -> (NSScreen, CGDirectDisplayID)? in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return nil }
            return (screen, id)
        }
        // Try first: macOS's permission check keeps saying no until Emebal
        // restarts, even after the user allowed it, while the capture itself
        // may already work. When it fails, macOS shows its own prompt (the
        // first time) or System Settings: Emebal adds no alert of its own,
        // which would cover macOS's.
        // The screen with the pointer opens last, so it takes the keyboard (Esc).
        let isUnderPointer = { (screen: NSScreen) in NSMouseInRect(mouse, screen.frame, false) }
        let ordered = screens.filter { !isUnderPointer($0.0) } + screens.filter { isUnderPointer($0.0) }
        Task {
            do {
                // One picture first, only to know the permission is there
                // before the user selects anything.
                if let (_, id) = ordered.last {
                    _ = try await Self.capture(displayID: id)
                }
                for (screen, id) in ordered {
                    showSelection(on: screen, displayID: id)
                }
            } catch {
                NSLog("Emebal: screen capture failed: %@", String(describing: error))
                if !CGRequestScreenCaptureAccess() {
                    NSSound.beep()
                }
            }
        }
    }

    /// Emebal's windows to put back where they were, each under the window
    /// that was just above it, once Emebal is active.
    private var windowPlaces: [(window: NSWindow, below: Int)] = []
    private var activationObserver: NSObjectProtocol?

    /// Makes Emebal the active app without bringing its windows forward.
    /// macOS raises an app's main window when it becomes active: a Compose
    /// window behind other apps would cover the area the user is about to
    /// select (and wouldn't even be in the picture, which leaves Emebal out).
    private func activateKeepingWindowOrder() {
        guard !NSApplication.shared.isActive else { return }
        windowPlaces = Self.windowPlaces()
        if activationObserver == nil, !windowPlaces.isEmpty {
            let asked = Date()
            activationObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    // Only this activation: not a later one, when the user
                    // clicks Compose to bring it forward.
                    if Date().timeIntervalSince(asked) < 2 {
                        self?.restoreWindowPlaces()
                    }
                    self?.stopObservingActivation()
                }
            }
        }
        NSApplication.shared.activate()
    }

    private func restoreWindowPlaces() {
        // Front to back, so a window that was under another of Emebal's goes
        // under it again, once that one is back in place.
        for (window, below) in windowPlaces where window.isVisible {
            window.order(.below, relativeTo: below)
        }
        windowPlaces = []
    }

    private func stopObservingActivation() {
        if let activationObserver {
            NotificationCenter.default.removeObserver(activationObserver)
            self.activationObserver = nil
        }
        windowPlaces = []
    }

    /// Emebal's visible windows (Compose, Stats…) that aren't in front, with
    /// the window just above each one, front to back.
    private static func windowPlaces() -> [(window: NSWindow, below: Int)] {
        NSApplication.shared.windows
            .filter { $0.isVisible && $0.level == .normal }
            .compactMap { window -> (window: NSWindow, below: Int, aboveCount: Int)? in
                guard let info = CGWindowListCopyWindowInfo(
                    .optionOnScreenAboveWindow, CGWindowID(window.windowNumber)
                ) as? [[String: Any]] else { return nil }
                // Front to back: the last one is just above the window.
                let above = info.filter { ($0[kCGWindowLayer as String] as? Int) == 0 }
                guard let number = above.last?[kCGWindowNumber as String] as? Int else { return nil }
                return (window, number, above.count)
            }
            .sorted { $0.aboveCount < $1.aboveCount }
            .map { ($0.window, $0.below) }
    }

    /// The whole display, without Emebal's own windows (the closing menu, an
    /// open translation).
    private static func capture(displayID: CGDirectDisplayID) async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw CocoaError(.featureUnsupported)
        }
        let emebal = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: emebal, exceptingWindows: [])
        let configuration = SCStreamConfiguration()
        let scale = CGFloat(filter.pointPixelScale)
        configuration.width = Int(filter.contentRect.width * scale)
        configuration.height = Int(filter.contentRect.height * scale)
        configuration.showsCursor = false
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
    }

    // MARK: Selecting an area

    private func showSelection(on screen: NSScreen, displayID: CGDirectDisplayID) {
        // A non-activating panel takes the keyboard (Esc) right away, even
        // while another app such as Slack stays active and refuses to hand
        // over; a plain window only got it after a first click.
        let window = KeyPanel(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.level = Self.selectionLevel
        window.isFloatingPanel = true
        window.hidesOnDeactivate = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.onCancel = { [weak self] in self?.close() }
        let area = SelectionArea()
        window.contentView = SelectionHostingView(rootView: SelectionView(
            area: area,
            onSelect: { [weak self] rect in self?.select(rect, on: screen, displayID: displayID) },
            onCancel: { [weak self] in self?.close() }
        ))
        window.setFrame(screen.frame, display: true)
        window.makeKeyAndOrderFront(nil)
        NSCursor.crosshair.set()
        selectionWindows.append(window)
    }

    /// The picture is taken now, when the drag ends: the translation shows
    /// what was in the area then.
    private func select(_ rect: CGRect, on screen: NSScreen, displayID: CGDirectDisplayID) {
        Task {
            do {
                let image = try await Self.capture(displayID: displayID)
                let scale = CGFloat(image.width) / screen.frame.width
                translate(rect, of: image, scale: scale, on: screen)
            } catch {
                NSLog("Emebal: screen capture failed: %@", String(describing: error))
                close()
            }
        }
    }

    // MARK: Showing the translation

    /// `rect` is in points, from the screen's top left.
    private func translate(_ rect: CGRect, of image: CGImage, scale: CGFloat, on screen: NSScreen) {
        closeTranslation()
        let pixels = CGRect(x: rect.minX * scale, y: rect.minY * scale, width: rect.width * scale, height: rect.height * scale).integral
        guard let crop = image.cropping(to: pixels) else { return }

        let model = ScreenTranslationModel(image: crop, scale: scale, settings: AppSettings.shared)
        let panel = KeyPanel(
            contentRect: NSRect(
                x: screen.frame.minX + rect.minX,
                y: screen.frame.maxY - rect.maxY,
                width: rect.width,
                height: rect.height
            ),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = Self.translationLevel
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.hasShadow = true
        panel.backgroundColor = .clear
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        // Esc, like ✕: back to selecting, for the next area.
        panel.onCancel = { [weak self] in self?.start() }
        panel.contentView = FirstMouseHostingView(rootView: ScreenTranslationView(model: model))
        panel.makeKeyAndOrderFront(nil)
        overlay = panel
        // The rest of the screen is live again.
        closeSelection()

        let toolbar = KeyPanel(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 36),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        toolbar.isFloatingPanel = true
        toolbar.level = Self.translationLevel
        toolbar.hidesOnDeactivate = false
        toolbar.hasShadow = true
        toolbar.backgroundColor = .clear
        toolbar.isOpaque = false
        toolbar.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        toolbar.onCancel = { [weak self] in self?.start() }
        toolbar.contentView = FirstMouseHostingView(rootView: ScreenToolbarView(
            model: model,
            onClose: { [weak self] in self?.start() },
            onResize: { [weak self, weak toolbar] size in
                guard let self, let toolbar, let overlay = self.overlay else { return }
                toolbar.setFrame(Self.toolbarFrame(size: size, next: overlay.frame, on: screen.visibleFrame), display: true)
            }
        ))
        panel.addChildWindow(toolbar, ordered: .above)
        self.toolbar = toolbar
        overlayModel = model
        model.start()
    }

    /// Under the area, or above it when there's no room under it, or inside
    /// its bottom edge when it fills the screen; always within the screen.
    static func toolbarFrame(size: CGSize, next area: NSRect, on visible: NSRect) -> NSRect {
        let gap: CGFloat = 8
        var y = area.minY - gap - size.height
        if y < visible.minY {
            y = area.maxY + gap
            if y + size.height > visible.maxY {
                y = max(visible.minY + gap, area.minY + gap)
            }
        }
        let x = min(max(area.minX, visible.minX + gap), visible.maxX - size.width - gap)
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    /// Under the menu bar, which stays usable while selecting.
    private static let selectionLevel = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue - 2)
    /// Above other apps' windows, such as a meeting in full screen.
    private static let translationLevel = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue - 1)

    private func closeTranslation() {
        toolbar?.orderOut(nil)
        toolbar = nil
        overlay?.orderOut(nil)
        overlay = nil
        overlayModel?.cancel()
        overlayModel = nil
    }

    /// The dimmed screen, once the area is selected or on Esc.
    private func closeSelection() {
        if !selectionWindows.isEmpty { NSCursor.arrow.set() }
        for window in selectionWindows { window.orderOut(nil) }
        selectionWindows = []
    }

    /// Esc while selecting: the translation and the dimmed screen.
    func close() {
        closeTranslation()
        closeSelection()
    }
}

/// Takes the first click even when Emebal isn't active yet: without it,
/// macOS uses that click to activate the window, and the drag only works on
/// the second try.
private class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The selection on each screen. Emebal stays in the background, where
/// macOS's pointer styles (SwiftUI's `pointerStyle`, cursor rects) don't
/// apply, so the view sets the crosshair itself on every move, on any screen.
/// The screen the pointer moves onto also takes the keyboard, for Esc.
private final class SelectionHostingView<Content: View>: FirstMouseHostingView<Content> {
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self && area.userInfo?["selection"] != nil {
            removeTrackingArea(area)
        }
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: ["selection": true]
        ))
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        let under = NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0)
        guard under == window?.windowNumber else { return }
        window?.makeKey()
        NSCursor.crosshair.set()
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        let under = NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0)
        (under == window?.windowNumber ? NSCursor.crosshair : NSCursor.arrow).set()
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        NSCursor.arrow.set()
    }

    override func mouseDragged(with event: NSEvent) {
        super.mouseDragged(with: event)
        NSCursor.crosshair.set()
    }

    override func cursorUpdate(with event: NSEvent) {
        NSCursor.crosshair.set()
    }
}

/// A borderless panel that still takes the keyboard, for Esc.
private final class KeyPanel: NSPanel {
    var onCancel: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

/// The area being selected on one screen; cleared when the drag was too
/// small to be an area.
@MainActor @Observable
private final class SelectionArea {
    var start: CGPoint?
    var current: CGPoint?

    var selection: CGRect? {
        guard let start, let current else { return nil }
        return CGRect(
            x: min(start.x, current.x),
            y: min(start.y, current.y),
            width: abs(start.x - current.x),
            height: abs(start.y - current.y)
        )
    }

    func clear() {
        start = nil
        current = nil
    }
}

/// The live screen, slightly dimmed, with the area being selected clear.
private struct SelectionView: View {
    let area: SelectionArea
    let onSelect: (CGRect) -> Void
    let onCancel: () -> Void

    private var selection: CGRect? { area.selection }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                // Almost invisible, so the window still takes the clicks in
                // the clear area (Emebal's windows aren't in the picture).
                Color.black.opacity(0.001)
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: geometry.size))
                    if let selection { path.addRect(selection) }
                }
                .fill(Color.black.opacity(0.3), style: FillStyle(eoFill: true))
                if let selection {
                    Rectangle()
                        .strokeBorder(Color.emebalClay, lineWidth: 2)
                        .frame(width: selection.width, height: selection.height)
                        .offset(x: selection.minX, y: selection.minY)
                } else {
                    Text("Select the text to translate. Esc to cancel.")
                        .font(.callout)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.regularMaterial, in: Capsule())
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .padding(.top, 48)
                }
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    area.start = value.startLocation
                    area.current = value.location
                }
                .onEnded { _ in
                    guard let selection, selection.width >= 8, selection.height >= 8 else {
                        area.clear()
                        return
                    }
                    onSelect(selection)
                }
        )
        .ignoresSafeArea()
    }
}

// MARK: Model

/// One block of text on screen, where it is, and its translation.
struct ScreenBlock: Identifiable {
    let id: Int
    let text: String
    /// A list item's bullet or number, shown before the translation.
    var marker: String? = nil
    /// The icons in the text, as "⟦1⟧", "⟦2⟧"… in `text`: shown again in
    /// the translation where it kept them.
    var icons: [CGImage] = []
    /// The background of the inline code in the text (between backticks),
    /// drawn again behind the code the translation kept.
    var code: Color? = nil
    /// The color of the words between "⟨" and "⟩" (a link), drawn in it
    /// again where the translation kept them.
    var color: Color? = nil
    /// Where the original text is, in points from the area's top left.
    let rect: CGRect
    /// Where the translation may go: the original's place, extended right and
    /// down to the next text, as translations are often longer.
    let room: CGRect
    let lineHeight: CGFloat
    /// A one-line original keeps a one-line translation, shrunk to fit:
    /// wrapping it would spill over the next row.
    let isOneLine: Bool
    let background: Color
    let foreground: Color
    /// Drawn like the original: bold, underlined.
    var isBold = false
    var isUnderlined = false
    var translation: String?
}

@MainActor
@Observable
final class ScreenTranslationModel {
    enum Status: Equatable {
        case reading
        case translating
        case claudeTranslating
        case done
        case message(String)
    }

    let image: CGImage
    /// Pixels per point.
    let scale: CGFloat
    private let settings: AppSettings
    var blocks: [ScreenBlock] = []
    var status: Status = .reading
    /// Shows the area as it was, from the toolbar or while pressing it.
    var isShowingOriginal = false
    var configuration: TranslationSession.Configuration?

    init(image: CGImage, scale: CGFloat, settings: AppSettings) {
        self.image = image
        self.scale = scale
        self.settings = settings
    }

    /// The engine the menu leaves on; the last one chosen here when both are
    /// on; none when both are off.
    nonisolated static func engine(isAppleEnabled: Bool, isClaudeEnabled: Bool, chosen: ScreenEngine) -> ScreenEngine? {
        switch (isAppleEnabled, isClaudeEnabled) {
        case (false, true): .claude
        case (true, false): .apple
        case (true, true): chosen
        case (false, false): nil
        }
    }

    /// Apple and Claude are both on in the menu: the toolbar switches
    /// between them. Otherwise it shows only the one that's on.
    var canChooseEngine: Bool { settings.isAppleEnabled && settings.isClaudeEnabled }

    /// The text found in the area, read once: changing the language only
    /// translates it again.
    private var textBlocks: [TextBlock] = []
    private var source: Locale.Language?
    /// Counts translations: results from an earlier language are ignored.
    private var request = 0

    var target: TargetLanguage { settings.targetLanguage }
    /// The engine for this area: the one the menu leaves on, or the last one
    /// chosen here when both are on. Follows the menu while the area is open:
    /// the toolbar translates again when it changes (`engineChanged`).
    var engine: ScreenEngine? {
        Self.engine(
            isAppleEnabled: settings.isAppleEnabled, isClaudeEnabled: settings.isClaudeEnabled, chosen: settings.screenEngine
        )
    }
    private var claudeTask: Task<Void, Never>?

    /// Translates again with the other engine, which becomes the choice for
    /// the next areas.
    func setEngine(_ engine: ScreenEngine) {
        guard canChooseEngine else { return }
        settings.screenEngine = engine
    }

    /// From the toolbar or the menu (an engine turned on or off).
    func engineChanged() {
        translate(into: target, isFirst: false)
    }

    func cancel() {
        claudeTask?.cancel()
    }

    func start() {
        let image = image
        Task {
            let found = await Task.detached { () -> [TextBlock]? in
                guard let lines = try? await ScreenText.lines(in: image) else { return nil }
                return ScreenText.blocks(from: lines).filter { ScreenText.hasWords($0.text) && !ScreenText.isOnlyCode($0.text) }
            }.value
            guard let found, !found.isEmpty,
                  let source = LanguageDetection.detect(found.map(\.text).joined(separator: "\n"))
            else {
                status = .message(String(localized: "No text to translate here."))
                return
            }
            textBlocks = found
            self.source = source
            translate(into: target, isFirst: true)
        }
    }

    /// Translates the area into `language`, which becomes the language for
    /// every translation, as in the panel.
    func setTarget(_ language: TargetLanguage) {
        guard language.id != target.id else { return }
        settings.targetLanguageID = language.id
        translate(into: language, isFirst: false)
    }

    private func translate(into target: TargetLanguage, isFirst: Bool) {
        guard let source else { return }
        request += 1
        let current = request
        blocks = []
        configuration = nil
        claudeTask?.cancel()
        if LanguageDetection.isSame(source, target.localeLanguage) {
            status = .message(String(localized: "This text is already in \(LanguageDetection.name(of: source))."))
            return
        }
        guard let engine else {
            status = .message(String(localized: "Both engines are turned off. Turn one on in the Emebal menu."))
            return
        }
        status = engine == .claude ? .claudeTranslating : .translating
        let image = image, scale = scale, textBlocks = textBlocks
        Task {
            let blocks = await Task.detached {
                Self.layout(textBlocks, in: image, scale: scale, skipping: target.localeLanguage)
            }.value
            guard current == request else { return }
            self.blocks = blocks
            switch engine {
            case .apple:
                configuration = TranslationSession.Configuration(source: source, target: target.localeLanguage)
            case .claude:
                translateWithClaude(into: target, request: current)
            }
            UsageLog.shared.record(UsageEntry(
                text: blocks.map(\.text).joined(separator: "\n"),
                source: source,
                target: target,
                trigger: .screen
            ))
        }
    }

    /// Sends every block to Claude at once, so it sees the whole screen as
    /// context; each block appears as soon as its line is written.
    private func translateWithClaude(into target: TargetLanguage, request current: Int) {
        let pieces = blocks.map(\.text)
        let ids = blocks.map(\.id)
        let model = settings.claudeModel
        claudeTask = Task {
            do {
                let result = try await ClaudeTranslator.translateScreen(
                    pieces, into: target, model: model,
                    onUsage: { usage in Task { @MainActor in ClaudeUsage.lastKnown = usage } },
                    onText: { written in
                        Task { @MainActor [weak self] in
                            self?.show(ClaudeTranslator.numberedLines(written, isComplete: false), ids: ids, request: current)
                        }
                    }
                )
                guard !Task.isCancelled, current == request else { return }
                show(result.translations, ids: ids, request: current)
                status = .done
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, current == request else { return }
                status = .message(error.localizedDescription)
            }
        }
    }

    private func show(_ translations: [Int: String], ids: [Int], request current: Int) {
        guard current == request else { return }
        for (number, translation) in translations where ids.indices.contains(number - 1) {
            if let index = blocks.firstIndex(where: { $0.id == ids[number - 1] }) {
                blocks[index].translation = translation
            }
        }
    }

    /// Runs in the view's `.translationTask`; each block appears as soon as
    /// Apple translated it.
    func translate(with session: TranslationSession) async {
        let current = request
        let requests = blocks.map { TranslationSession.Request(sourceText: $0.text, clientIdentifier: String($0.id)) }
        do {
            for try await response in session.translate(batch: requests) {
                guard current == request else { return }
                guard let id = response.clientIdentifier.flatMap(Int.init),
                      let index = blocks.firstIndex(where: { $0.id == id })
                else { continue }
                blocks[index].translation = response.targetText
            }
            if current == request { status = .done }
        } catch is CancellationError {
            return
        } catch {
            status = .message(error.localizedDescription)
        }
    }

    /// Places the blocks, in points, with the colors to draw them in. Blocks
    /// already in the target language are left as they are.
    nonisolated static func layout(
        _ textBlocks: [TextBlock], in image: CGImage, scale: CGFloat, skipping target: Locale.Language
    ) -> [ScreenBlock] {
        let sampler = PixelSampler(image)
        let rects = textBlocks.map(\.rect)
        let size = CGSize(width: CGFloat(image.width), height: CGFloat(image.height))
        // Text of about the same size gets the same size: lines' heights are
        // still a few pixels apart. Close enough that a card's title, a
        // third larger than its text, keeps its own size.
        let heights = textBlocks.map(\.lineHeight)
        func commonHeight(_ height: CGFloat) -> CGFloat {
            let alike = heights.filter { $0 > height * 0.88 && $0 < height * 1.14 }.sorted()
            return alike.isEmpty ? height : alike[alike.count / 2]
        }
        return textBlocks.enumerated().compactMap { index, block in
            // Left as it is when already in the target language. Mixed text
            // with any Japanese, Chinese or Korean in it ("Remo4 HW改善")
            // still needs translating into other languages.
            if let language = LanguageDetection.detect(block.text), LanguageDetection.isSame(language, target),
               !(ScreenText.hasCJK(block.text) && !ScreenText.isCJK(target)) {
                return nil
            }
            // Covers all of its code's background, which is taller than the
            // text.
            var rect = block.lines.flatMap(\.code).reduce(block.rect) { $0.union($1.rect) }
            // A bullet stays as it was, the same size and place as the others
            // (and as one Vision didn't read): the translation starts after it.
            var marker = block.marker.map(ScreenText.shownMarker)
            if let original = block.marker, original.count == 1, Int(original) == nil,
               let first = block.lines.first, let sampler {
                let clusters = ScreenText.inkClusters(in: first.rect, sampler: sampler)
                if clusters.count > 1 {
                    let start = clusters[1].minX - 2
                    rect = CGRect(x: start, y: rect.minY, width: rect.maxX - start, height: rect.height)
                    marker = nil
                }
            }
            let room = Self.room(for: rect, among: rects, in: size)
            // Around a line that starts in code, the code's color: the page's
            // is known.
            let background = block.code?.page ?? sampler?.background(around: rect) ?? .init(red: 1, green: 1, blue: 1)
            let foreground = sampler?.foreground(in: rect, background: background) ?? .init(red: 0, green: 0, blue: 0)
            // Every icon or none: a translation can only keep them all.
            let icons = block.icons.compactMap { image.cropping(to: $0.integral) }
            let iconCount = block.text.filter { $0 == ScreenText.icon }.count
            let hasIcons = !icons.isEmpty && icons.count == iconCount && icons.count == block.icons.count
            return ScreenBlock(
                id: index,
                text: hasIcons ? ScreenText.numberingIcons(block.text) : ScreenText.withoutIcons(block.text),
                marker: marker,
                icons: hasIcons ? icons : [],
                code: block.code?.background.color,
                color: block.color?.color,
                rect: rect.scaled(by: 1 / scale),
                room: room.scaled(by: 1 / scale),
                lineHeight: commonHeight(block.lineHeight) / scale,
                isOneLine: block.lines.count == 1,
                background: background.color,
                foreground: foreground.color,
                isBold: block.isBold,
                isUnderlined: block.isUnderlined
            )
        }
    }

    /// The block's rectangle, extended right to the next text on the same
    /// lines and down to the next text below, so a longer translation can wrap.
    nonisolated static func room(for rect: CGRect, among rects: [CGRect], in size: CGSize) -> CGRect {
        let gap = rect.height * 0.5
        let rightLimit = rects
            .filter { $0.minX >= rect.maxX - 1 && $0.minY < rect.maxY && $0.maxY > rect.minY }
            .map { $0.minX - gap }
            .min() ?? size.width
        let bottomLimit = rects
            .filter { $0.minY >= rect.maxY - 1 && $0.minX < max(rect.maxX, rightLimit) && $0.maxX > rect.minX }
            .map { $0.minY - gap * 0.5 }
            .min() ?? size.height
        return CGRect(
            x: rect.minX,
            y: rect.minY,
            width: max(rect.width, rightLimit - rect.minX),
            height: max(rect.height, bottomLimit - rect.minY)
        )
    }
}

private extension CGRect {
    func scaled(by factor: CGFloat) -> CGRect {
        CGRect(x: minX * factor, y: minY * factor, width: width * factor, height: height * factor)
    }
}

extension RGB {
    var color: Color { Color(red: red, green: green, blue: blue) }
}

// MARK: View

/// The area as it was, with each block's translation drawn over it. Press
/// and hold to see the original.
private struct ScreenTranslationView: View {
    @Bindable var model: ScreenTranslationModel

    var body: some View {
        ZStack(alignment: .topLeading) {
            Image(decorative: model.image, scale: model.scale)
            if !model.isShowingOriginal {
                ForEach(model.blocks) { block in
                    if let translation = block.translation {
                        translated(block, translation)
                    }
                }
            }
        }
        .frame(
            width: CGFloat(model.image.width) / model.scale,
            height: CGFloat(model.image.height) / model.scale,
            alignment: .topLeading
        )
        .overlay {
            Rectangle().strokeBorder(Color.emebalClay, lineWidth: 2)
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in model.isShowingOriginal = true }
                .onEnded { _ in model.isShowingOriginal = false }
        )
        .translationTask(model.configuration) { session in
            await model.translate(with: session)
        }
    }

    /// The translation after the list marker, with the icons back where it
    /// kept them, at the size of the text (without them when it didn't keep
    /// them all), and its inline code on the code's background.
    private func translationText(_ block: ScreenBlock, _ translation: String, size: CGFloat) -> Text {
        let marker = block.marker.map { "\($0) " } ?? ""
        let pieces = block.icons.isEmpty ? nil : ScreenText.pieces(of: translation, icons: block.icons.count)
        var styles = ScreenText.StyleState(translation, code: block.code != nil)
        return (pieces ?? [.text(ScreenText.withoutIcons(translation))]).reduce(Text(verbatim: marker)) { text, piece in
            switch piece {
            case .text(let string):
                return styles.spans(in: string).reduce(text) { text, span in
                    guard span.isCode else {
                        let plain = Text(verbatim: span.text)
                        return text + (span.isColored ? block.color.map { plain.foregroundStyle($0) } ?? plain : plain)
                    }
                    // Thin spaces in the text's own font make room for the
                    // background's padding (in a monospaced font, a space is
                    // as wide as a letter).
                    return text + Text(verbatim: "\u{2009}")
                        + Text(verbatim: span.text.trimmingCharacters(in: .whitespaces))
                            .font(.system(size: size * 0.88, design: .monospaced))
                            .foregroundStyle(span.isColored ? block.color ?? block.foreground : block.foreground)
                            .customAttribute(CodeBackground())
                        + Text(verbatim: "\u{2009}")
                }
            case .icon(let index):
                let icon = block.icons[index]
                let image = Image(decorative: icon, scale: CGFloat(icon.height) / (size * 1.15))
                return text + Text(image).baselineOffset(-size * 0.2)
            }
        }
    }

    private func translated(_ block: ScreenBlock, _ translation: String) -> some View {
        ZStack(alignment: .topLeading) {
            // Hide the original, in its own background color.
            Rectangle()
                .fill(block.background)
                .frame(width: block.rect.width + 4, height: block.rect.height + 4)
                .offset(x: block.rect.minX - 2, y: block.rect.minY - 2)
            translationText(block, translation, size: max(9, block.lineHeight * 0.72))
                .font(.system(size: max(9, block.lineHeight * 0.72), weight: block.isBold ? .bold : .regular))
                .underline(block.isUnderlined)
                .foregroundStyle(block.foreground)
                .lineLimit(block.isOneLine ? 1 : nil)
                .truncationMode(.tail)
                .minimumScaleFactor(block.isOneLine ? 0.6 : 0.5)
                .textRenderer(CodeBackgroundRenderer(color: block.code))
                .background(block.background)
                .help(ScreenText.withoutIcons(translation).filter { $0 != "⟨" && $0 != "⟩" })
                .frame(
                    width: block.room.width,
                    height: block.isOneLine ? block.rect.height : block.room.height,
                    alignment: block.isOneLine ? .leading : .topLeading
                )
                .offset(x: block.room.minX, y: block.isOneLine ? block.rect.minY : block.room.minY)
        }
    }
}

/// Marks inline code in a translation's text.
private struct CodeBackground: TextAttribute {}

/// Draws a rounded background behind inline code, like the original's.
private struct CodeBackgroundRenderer: TextRenderer {
    let color: Color?

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        if let color {
            for line in layout {
                for run in line where run[CodeBackground.self] != nil {
                    let bounds = run.typographicBounds.rect
                    let rect = bounds.insetBy(dx: -bounds.height * 0.2, dy: -1)
                    context.fill(Path(roundedRect: rect, cornerRadius: rect.height * 0.2), with: .color(color))
                }
            }
        }
        for line in layout {
            context.draw(line)
        }
    }
}

/// The controls of a screen translation, in a small bar next to the area,
/// never over it: they stay readable whatever the area's size or place.
private struct ScreenToolbarView: View {
    @Bindable var model: ScreenTranslationModel
    let onClose: () -> Void
    let onResize: (CGSize) -> Void

    var body: some View {
        HStack(spacing: 8) {
            if model.canChooseEngine, let engine = model.engine {
                Picker("Translation", selection: Binding(get: { engine }, set: { model.setEngine($0) })) {
                    Text("Apple").tag(ScreenEngine.apple)
                    Text(verbatim: "Claude").tag(ScreenEngine.claude)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .help("Apple translates on your Mac in about a second. Claude is more natural and takes a few seconds, through your Claude Code.")
            }

            TargetLanguageMenu(target: model.target, onSelect: model.setTarget)

            status

            Toggle("Original", isOn: $model.isShowingOriginal)
                .toggleStyle(.button)
                .help("Show the original text")

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .fontWeight(.semibold)
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.borderless)
            .help("Close this translation and select another area (Esc).")
        }
        .controlSize(.small)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
        .fixedSize()
        .onGeometryChange(for: CGSize.self, of: \.size) { onResize($0) }
        .onChange(of: model.engine) { model.engineChanged() }
    }

    @ViewBuilder
    private var status: some View {
        switch model.status {
        case .reading:
            progress(String(localized: "Reading text…"))
        case .translating:
            progress(String(localized: "Translating…"))
        case .claudeTranslating:
            progress(String(localized: "Claude is translating…"))
        case .done:
            EmptyView()
        case .message(let message):
            // Whole, on more lines when it's long: the bar has no room to
            // grow wider than the area.
            Text(message)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: Self.messageWidth(message), alignment: .leading)
        }
    }

    private static func messageWidth(_ message: String) -> CGFloat {
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        return min(ceil((message as NSString).size(withAttributes: [.font: font]).width) + 2, 260)
    }

    private func progress(_ text: String) -> some View {
        HStack(spacing: 4) {
            ProgressView().controlSize(.mini)
            Text(text).foregroundStyle(.secondary)
        }
    }
}
