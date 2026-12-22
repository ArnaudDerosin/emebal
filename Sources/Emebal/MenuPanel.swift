import AppKit
import SwiftUI

/// What the menu-bar icon opens: a small panel that looks like a menu, like
/// macOS's own Wi-Fi and Sound menus, so switches and choices can be changed
/// one after another without it closing. Actions (Translate Clipboard, Quit)
/// close it, as menu items do.
struct MenuPanel: View {
    @Bindable var settings: AppSettings
    let loginItem: LoginItem
    let onTranslateClipboard: () -> Void
    let onTranslateScreen: () -> Void
    let onShowStats: () -> Void
    let onCompose: () -> Void

    /// Read when the panel opens: the user may have changed it in System Settings.
    @State private var isAccessibilityAllowed = DoubleCopyMonitor.isTrusted
    private let updates = UpdateChecker.shared
    private let shortcut = GlobalShortcut.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: "Emebal")
                    .fontWeight(.semibold)
                Spacer()
                // An Easter egg: it looks like a plain label, but opens the
                // statistics.
                Button {
                    closeMenu()
                    onShowStats()
                } label: {
                    Text("Version \(AppInfo.version)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, menuInset)
            .padding(.vertical, 6)

            if let release = updates.available, !updates.isSkipped(release) {
                MenuDivider()
                MenuAction("Emebal \(release.version) Is Available…", icon: NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: nil)) {
                    closeMenu()
                    updates.showUpdate()
                }
            }

            MenuDivider()
            // ⌘C C only works with Accessibility allowed: otherwise the menu
            // offers to allow it, further down.
            MenuAction(
                "Translate Clipboard",
                shortcut: isAccessibilityAllowed ? "⌘C C" : nil,
                icon: MenuBarIcon.wedges
            ) {
                closeMenu()
                onTranslateClipboard()
            }
            MenuAction(
                "Translate Screen Area…",
                shortcut: shortcut.isUnavailable ? nil : settings.screenShortcut.symbols,
                icon: NSImage(systemSymbolName: "text.viewfinder", accessibilityDescription: nil)) {
                closeMenu()
                onTranslateScreen()
            }
            MenuAction("Compose…", icon: MenuBarIcon.compose) {
                closeMenu()
                onCompose()
            }

            MenuDivider()
            // The columns, in the same order as in the panel. Claude's own
            // settings sit under its switch, and only while it's on.
            MenuSectionTitle("Translation")
            MenuSwitch("Original", isOn: $settings.isSourceShown)
            MenuSwitch("Apple Translation", isOn: $settings.isAppleEnabled)
            MenuSwitch("Claude", isOn: $settings.isClaudeEnabled)
            Reveal(isShown: settings.isClaudeEnabled) {
                MenuSubgroup {
                    MenuChoice("Model", selection: $settings.claudeModel) {
                        ForEach(ClaudeModel.allCases) { model in
                            Text(model.displayName).tag(model)
                        }
                    }
                    MenuSwitch(
                        "Keep Claude Ready",
                        detail: "Faster translations · uses about 270 MB of memory",
                        isOn: $settings.keepsClaudeReady
                    )
                }
            }

            MenuDivider()
            MenuSectionTitle("Panel")
            MenuRow("Text Size") {
                ClaySegments(
                    "Text Size",
                    selection: $settings.textSize,
                    options: TextSize.allCases.map { ($0, $0.displayName) },
                    // Each name at a size of its own, to show what it does.
                    pointSize: { [.small: 10, .medium: 11.5, .large: 13][$0] ?? 11 }
                )
            }
            MenuSwitch("Close When Clicking Outside", isOn: $settings.closesOnClickOutside)

            MenuDivider()
            MenuChoice(
                "Screen Area Shortcut",
                detail: shortcut.isUnavailable ? "Another app uses this shortcut" : nil,
                selection: $settings.screenShortcut
            ) {
                ForEach(ScreenShortcut.allCases) { option in
                    Text(verbatim: option.displayName).tag(option)
                }
            }
            MenuSwitch("Open at Login", isOn: Binding(
                get: { loginItem.isEnabled },
                set: { loginItem.setEnabled($0) }
            ))
            MenuAction(updates.isChecking ? "Checking for Updates…" : "Check for Updates…") {
                closeMenu()
                Task { await updates.check() }
            }
            .disabled(updates.isChecking)
            if !isAccessibilityAllowed {
                MenuAction("Allow Accessibility to Use ⌘C C…") {
                    closeMenu()
                    DoubleCopyMonitor.requestPermission()
                }
            }

            MenuDivider()
            MenuAction("Quit Emebal", shortcut: "⌘Q") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .padding(.vertical, 5)
        .frame(width: 290)
        .animation(.smooth(duration: 0.28), value: settings.isClaudeEnabled)
        .onAppear {
            loginItem.refresh()
            isAccessibilityAllowed = DoubleCopyMonitor.isTrusted
        }
        .onExitCommand(perform: closeMenu)
    }

    /// The panel is the key window while it's open.
    private func closeMenu() {
        NSApplication.shared.keyWindow?.close()
    }
}

/// The horizontal margin of the rows, as in a menu.
private let menuInset: CGFloat = 14

/// A row with a label on the left and a control on the right.
private struct MenuRow<Control: View>: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @ViewBuilder let control: () -> Control

    init(
        _ title: LocalizedStringKey,
        detail: LocalizedStringKey? = nil,
        @ViewBuilder control: @escaping () -> Control
    ) {
        self.title = title
        self.detail = detail
        self.control = control
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .lineLimit(1)
                if let detail {
                    // Wraps rather than hiding the end, which says the cost.
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 12)
            control()
        }
        .padding(.horizontal, menuInset)
        .padding(.vertical, 4)
    }
}

/// Opens and closes its content by its height, which also grows and shrinks
/// the menu with it, frame by frame. (A transition would only move the rows,
/// and the menu would jump to its new height at once.)
private struct Reveal<Content: View>: View {
    let isShown: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        RevealFrame(progress: isShown ? 1 : 0, content: content)
            .accessibilityHidden(!isShown)
            .allowsHitTesting(isShown)
            .disabled(!isShown)
    }
}

private struct RevealFrame<Content: View>: View, @preconcurrency Animatable {
    var progress: CGFloat
    @ViewBuilder let content: () -> Content
    @State private var height: CGFloat = 0

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        content()
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            // The rows fade in once they're mostly uncovered, and out first.
            .opacity(Double(max(0, progress * 1.6 - 0.6)))
            .frame(height: progress >= 1 ? nil : height * progress, alignment: .top)
            .clipped()
    }
}

/// Settings that belong to the row above: indented, with a thin clay line
/// on their left.
private struct MenuSubgroup<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .padding(.leading, 12)
        .overlay(alignment: .leading) {
            Capsule()
                .fill(Color.emebalClay)
                .frame(width: 2)
                .padding(.vertical, 5)
                .padding(.leading, menuInset)
        }
        .clipped()
    }
}

/// An on/off setting, with a small switch like in the Wi-Fi menu.
private struct MenuSwitch: View {
    let title: LocalizedStringKey
    /// A small gray line under the title, for what the setting costs.
    var detail: LocalizedStringKey?
    @Binding var isOn: Bool

    init(_ title: LocalizedStringKey, detail: LocalizedStringKey? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.detail = detail
        self._isOn = isOn
    }

    var body: some View {
        MenuRow(title, detail: detail) {
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .tint(.emebalClay)
                .labelsHidden()
                .controlSize(.mini)
        }
    }
}

/// A setting with several values, shown as a compact pop-up button.
private struct MenuChoice<Value: Hashable, Options: View>: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @Binding var selection: Value
    @ViewBuilder let options: () -> Options

    init(
        _ title: LocalizedStringKey,
        detail: LocalizedStringKey? = nil,
        selection: Binding<Value>,
        @ViewBuilder options: @escaping () -> Options
    ) {
        self.title = title
        self.detail = detail
        self._selection = selection
        self.options = options
    }

    var body: some View {
        MenuRow(title, detail: detail) {
            // As wide as the selected value needs, up to a limit: a pop-up
            // button is otherwise as wide as its longest option.
            Picker(title, selection: $selection, content: options)
                .labelsHidden()
                .controlSize(.small)
                .frame(maxWidth: 150, alignment: .trailing)
        }
    }
}

/// An action, highlighted on hover like a menu item.
private struct MenuAction: View {
    let title: LocalizedStringKey
    var shortcut: String?
    /// A small template image on the right, where switches sit in other rows.
    var icon: NSImage?
    let action: () -> Void
    @State private var isHovered = false

    init(_ title: LocalizedStringKey, shortcut: String? = nil, icon: NSImage? = nil, action: @escaping () -> Void) {
        self.title = title
        self.shortcut = shortcut
        self.icon = icon
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                if let shortcut {
                    Text(verbatim: shortcut)
                        .foregroundStyle(isHovered ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary))
                }
                if let icon {
                    Image(nsImage: icon)
                        .foregroundStyle(isHovered ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary))
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(isHovered ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, menuInset - 5)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(isHovered ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 5)
        .onHover { isHovered = $0 }
    }
}

/// A small gray title above a group of settings.
private struct MenuSectionTitle: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, menuInset)
            .padding(.top, 2)
            .padding(.bottom, 2)
    }
}

private struct MenuDivider: View {
    var body: some View {
        Divider()
            .padding(.horizontal, menuInset - 4)
            .padding(.vertical, 5)
    }
}

/// A segmented control whose chosen segment is in Emebal's clay, like the
/// switches. (A native segmented control can't be given a color on macOS.)
private struct ClaySegments<Value: Hashable>: View {
    let title: LocalizedStringKey
    @Binding var selection: Value
    let options: [(value: Value, name: String)]
    var pointSize: (Value) -> CGFloat = { _ in 11 }

    init(
        _ title: LocalizedStringKey,
        selection: Binding<Value>,
        options: [(Value, String)],
        pointSize: @escaping (Value) -> CGFloat = { _ in 11 }
    ) {
        self.title = title
        self._selection = selection
        self.options = options.map { (value: $0.0, name: $0.1) }
        self.pointSize = pointSize
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button { selection = option.value } label: {
                    // As wide as in bold whether chosen or not, so choosing
                    // another one doesn't shift the others.
                    ZStack {
                        Text(option.name)
                            .font(.system(size: pointSize(option.value), weight: .semibold))
                            .hidden()
                        Text(option.name)
                            .font(.system(size: pointSize(option.value), weight: isSelected ? .semibold : .regular))
                    }
                        .foregroundStyle(isSelected ? AnyShapeStyle(Color.emebalOnClay) : AnyShapeStyle(.primary))
                        .padding(.horizontal, 8)
                        // The same height for all, whatever their text size.
                        .frame(height: 19)
                        .background(
                            isSelected ? AnyShapeStyle(Color.emebalClay) : AnyShapeStyle(.clear),
                            in: RoundedRectangle(cornerRadius: 5)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 7))
        .fixedSize()
        .animation(.snappy(duration: 0.15), value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}
