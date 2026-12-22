import Carbon.HIToolbox
import Observation

/// The key combination that opens Translate Screen Area from any app, like
/// macOS's ⇧⌘4 for a screenshot. macOS gives it to Emebal alone, so the app in
/// front doesn't also receive it, and it needs no permission: unlike ⌘C C,
/// Emebal doesn't watch the keyboard for it.
@MainActor
@Observable
final class GlobalShortcut {
    static let shared = GlobalShortcut()

    /// What the shortcut does: set once, at launch.
    @ObservationIgnored var onPress: () -> Void = {}

    /// True when macOS refused the combination, usually because another app
    /// already uses it.
    private(set) var isUnavailable = false

    @ObservationIgnored private var hotKey: EventHotKeyRef?
    @ObservationIgnored private var handler: EventHandlerRef?

    private init() {}

    /// Replaces the current combination with this one, or removes it.
    func update(_ shortcut: ScreenShortcut) {
        if let hotKey {
            UnregisterEventHotKey(hotKey)
            self.hotKey = nil
        }
        isUnavailable = false
        guard let keyCode = shortcut.keyCode else { return }
        installHandler()
        var ref: EventHotKeyRef?
        // "Emeb": tells Emebal's shortcut apart from any other app's.
        let id = EventHotKeyID(signature: 0x456D_6562, id: 1)
        let status = RegisterEventHotKey(keyCode, shortcut.carbonModifiers, id, GetApplicationEventTarget(), 0, &ref)
        if status == noErr, let ref {
            hotKey = ref
        } else {
            NSLog("Emebal: couldn't register the screen shortcut (%d)", status)
            isUnavailable = true
        }
    }

    private func installHandler() {
        guard handler == nil else { return }
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            // macOS calls this on the main thread.
            MainActor.assumeIsolated {
                GlobalShortcut.shared.onPress()
            }
            return noErr
        }, 1, &pressed, nil, &handler)
    }
}

extension ScreenShortcut {
    /// The key, by its place on the keyboard (as in US English), so it's the
    /// same key whatever the keyboard layout. Nil when off.
    var keyCode: UInt32? {
        switch self {
        case .shiftCommand2, .controlShiftCommand2: UInt32(kVK_ANSI_2)
        case .controlOptionCommandT: UInt32(kVK_ANSI_T)
        case .off: nil
        }
    }

    var carbonModifiers: UInt32 {
        switch self {
        case .shiftCommand2: UInt32(shiftKey | cmdKey)
        case .controlShiftCommand2: UInt32(controlKey | shiftKey | cmdKey)
        case .controlOptionCommandT: UInt32(controlKey | optionKey | cmdKey)
        case .off: 0
        }
    }
}
