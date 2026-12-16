import AppKit
import ScreenCaptureKit
import SwiftUI
import Translation

/// Translate Screen Area: freezes the screen, lets the user select an area,
/// then draws Apple's translation over the text, in place, like a camera
/// translation app. The text is read and translated on the Mac.
@MainActor
final class ScreenTranslator {
    private var selectionWindow: NSWindow?
    private var overlay: NSPanel?

    func start() {
        close()
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main,
              let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        else { return }
        // Try first: macOS's permission check keeps saying no until Emebal
        // restarts, even after the user allowed it, while the capture itself
        // may already work.
        Task {
            do {
                let image = try await Self.capture(displayID: displayID)
                showSelection(image, on: screen)
            } catch {
                askForPermission()
            }
        }
    }

    private func askForPermission() {
        // Shows macOS's prompt the first time only.
        if !Self.hasAsked {
            Self.hasAsked = true
            CGRequestScreenCaptureAccess()
            return
        }
        NSApplication.shared.activate()
        let alert = NSAlert()
        alert.messageText = String(localized: "Allow Emebal to Read Your Screen")
        alert.informativeText = String(localized: "Turn on Emebal in System Settings → Privacy & Security → Screen & System Audio Recording. If it's already on, quit and reopen Emebal: macOS applies the change after a restart. The text is read on your Mac.")
        alert.addButton(withTitle: String(localized: "Quit & Reopen"))
        alert.addButton(withTitle: String(localized: "Open System Settings"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            Self.relaunch()
        case .alertSecondButtonReturn:
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                NSWorkspace.shared.open(url)
            }
        default:
            break
        }
    }

    private static var hasAsked: Bool {
        get { UserDefaults.standard.bool(forKey: "screenCaptureAsked") }
        set { UserDefaults.standard.set(newValue, forKey: "screenCaptureAsked") }
    }

    /// Opens a new copy once this one has quit (only one copy runs at a time).
    private static func relaunch() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.2; done; open \"$0\"", Bundle.main.bundlePath]
        try? process.run()
        NSApp.terminate(nil)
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

    private func showSelection(_ image: CGImage, on screen: NSScreen) {
        let scale = CGFloat(image.width) / screen.frame.width
        let window = KeyWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.level = .screenSaver
        window.isOpaque = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.onCancel = { [weak self] in self?.close() }
        window.contentView = FirstMouseHostingView(rootView: SelectionView(
            image: image,
            scale: scale,
            onSelect: { [weak self] rect in self?.translate(rect, of: image, scale: scale, on: screen) },
            onCancel: { [weak self] in self?.close() }
        ))
        window.setFrame(screen.frame, display: true)
        NSApplication.shared.activate()
        window.makeKeyAndOrderFront(nil)
        selectionWindow = window
    }

    // MARK: Showing the translation

    /// `rect` is in points, from the screen's top left.
    private func translate(_ rect: CGRect, of image: CGImage, scale: CGFloat, on screen: NSScreen) {
        selectionWindow?.orderOut(nil)
        selectionWindow = nil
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
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.hasShadow = true
        panel.backgroundColor = .clear
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.onCancel = { [weak self] in self?.close() }
        panel.contentView = FirstMouseHostingView(rootView: ScreenTranslationView(
            model: model,
            onClose: { [weak self] in self?.close() }
        ))
        panel.makeKeyAndOrderFront(nil)
        overlay = panel
        model.start()
    }

    func close() {
        selectionWindow?.orderOut(nil)
        selectionWindow = nil
        overlay?.orderOut(nil)
        overlay = nil
    }
}

/// Takes the first click even when Emebal isn't active yet: without it,
/// macOS uses that click to activate the window, and the drag only works on
/// the second try.
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// A borderless window that still takes the keyboard, for Esc.
private final class KeyWindow: NSWindow {
    var onCancel: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

private final class KeyPanel: NSPanel {
    var onCancel: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

/// The frozen screen, slightly dimmed, with the area being selected clear.
private struct SelectionView: View {
    let image: CGImage
    let scale: CGFloat
    let onSelect: (CGRect) -> Void
    let onCancel: () -> Void

    @State private var start: CGPoint?
    @State private var current: CGPoint?

    private var selection: CGRect? {
        guard let start, let current else { return nil }
        return CGRect(
            x: min(start.x, current.x),
            y: min(start.y, current.y),
            width: abs(start.x - current.x),
            height: abs(start.y - current.y)
        )
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                Image(decorative: image, scale: scale)
                    .resizable()
                    .frame(width: geometry.size.width, height: geometry.size.height)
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
        .pointerStyle(.rectSelection)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    start = value.startLocation
                    current = value.location
                }
                .onEnded { _ in
                    guard let selection, selection.width >= 8, selection.height >= 8 else {
                        start = nil
                        current = nil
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
    /// Where the original text is, in points from the area's top left.
    let rect: CGRect
    /// Where the translation may go: the original's place, extended right and
    /// down to the next text, as translations are often longer.
    let room: CGRect
    let lineHeight: CGFloat
    let background: Color
    let foreground: Color
    var translation: String?
}

@MainActor
@Observable
final class ScreenTranslationModel {
    enum Status: Equatable {
        case reading
        case translating
        case done
        case message(String)
    }

    let image: CGImage
    /// Pixels per point.
    let scale: CGFloat
    private let settings: AppSettings
    var blocks: [ScreenBlock] = []
    var status: Status = .reading
    var configuration: TranslationSession.Configuration?

    init(image: CGImage, scale: CGFloat, settings: AppSettings) {
        self.image = image
        self.scale = scale
        self.settings = settings
    }

    func start() {
        let image = image
        let scale = scale
        let target = settings.targetLanguage
        Task {
            let found = await Task.detached { () -> (Locale.Language?, [ScreenBlock])? in
                guard let lines = try? await ScreenText.lines(in: image) else { return nil }
                let textBlocks = ScreenText.blocks(from: lines).filter { ScreenText.hasWords($0.text) }
                let source = LanguageDetection.detect(textBlocks.map(\.text).joined(separator: "\n"))
                let blocks = Self.layout(textBlocks, in: image, scale: scale, skipping: target.localeLanguage)
                return (source, blocks)
            }.value
            guard let (source, blocks) = found, !blocks.isEmpty, let source else {
                status = .message(String(localized: "No text to translate here."))
                return
            }
            self.blocks = blocks
            if LanguageDetection.isSame(source, target.localeLanguage) {
                status = .message(String(localized: "This text is already in \(LanguageDetection.name(of: source))."))
                return
            }
            status = .translating
            configuration = TranslationSession.Configuration(source: source, target: target.localeLanguage)
            UsageLog.shared.record(UsageEntry(
                text: blocks.map(\.text).joined(separator: "\n"),
                source: source,
                target: target,
                trigger: .screen
            ))
        }
    }

    /// Runs in the view's `.translationTask`; each block appears as soon as
    /// Apple translated it.
    func translate(with session: TranslationSession) async {
        let requests = blocks.map { TranslationSession.Request(sourceText: $0.text, clientIdentifier: String($0.id)) }
        do {
            for try await response in session.translate(batch: requests) {
                guard let id = response.clientIdentifier.flatMap(Int.init),
                      let index = blocks.firstIndex(where: { $0.id == id })
                else { continue }
                blocks[index].translation = response.targetText
            }
            status = .done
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
        return textBlocks.enumerated().compactMap { index, block in
            if let language = LanguageDetection.detect(block.text), LanguageDetection.isSame(language, target) {
                return nil
            }
            let rect = block.rect
            let room = Self.room(for: rect, among: rects, in: size)
            let background = sampler?.background(around: rect) ?? .init(red: 1, green: 1, blue: 1)
            let foreground = sampler?.foreground(in: rect, background: background) ?? .init(red: 0, green: 0, blue: 0)
            return ScreenBlock(
                id: index,
                text: block.text,
                rect: rect.scaled(by: 1 / scale),
                room: room.scaled(by: 1 / scale),
                lineHeight: block.lineHeight / scale,
                background: background.color,
                foreground: foreground.color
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

// MARK: Colors

struct RGB: Sendable {
    var red: Double
    var green: Double
    var blue: Double

    var color: Color { Color(red: red, green: green, blue: blue) }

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

// MARK: View

/// The area as it was, with each block's translation drawn over it. Press
/// and hold to see the original.
private struct ScreenTranslationView: View {
    let model: ScreenTranslationModel
    let onClose: () -> Void

    @State private var isShowingOriginal = false
    @State private var isHovering = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Image(decorative: model.image, scale: model.scale)
            if !isShowingOriginal {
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
        .overlay(alignment: .bottomTrailing) { statusLabel }
        .overlay(alignment: .topTrailing) {
            if isHovering {
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.emebalClay)
                }
                .buttonStyle(.plain)
                .help("Close (Esc)")
                .padding(6)
            }
        }
        .overlay {
            Rectangle().strokeBorder(Color.emebalClay, lineWidth: 2)
        }
        .onHover { isHovering = $0 }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isShowingOriginal = true }
                .onEnded { _ in isShowingOriginal = false }
        )
        .translationTask(model.configuration) { session in
            await model.translate(with: session)
        }
    }

    private func translated(_ block: ScreenBlock, _ translation: String) -> some View {
        ZStack(alignment: .topLeading) {
            // Hide the original, in its own background color.
            Rectangle()
                .fill(block.background)
                .frame(width: block.rect.width + 4, height: block.rect.height + 4)
                .offset(x: block.rect.minX - 2, y: block.rect.minY - 2)
            Text(translation)
                .font(.system(size: max(9, block.lineHeight * 0.72)))
                .foregroundStyle(block.foreground)
                .minimumScaleFactor(0.5)
                .background(block.background)
                .frame(width: block.room.width, height: block.room.height, alignment: .topLeading)
                .offset(x: block.room.minX, y: block.room.minY)
        }
    }

    @ViewBuilder
    private var statusLabel: some View {
        let text: String? = switch model.status {
        case .reading: String(localized: "Reading text…")
        case .translating: String(localized: "Translating…")
        case .done: nil
        case .message(let message): message
        }
        if let text {
            Text(text)
                .font(.caption)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.regularMaterial, in: Capsule())
                .padding(8)
        }
    }
}
