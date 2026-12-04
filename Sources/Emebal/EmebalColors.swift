import SwiftUI

/// Emebal's clay, from the app icon, for what's on or chosen: the Compose
/// button, the switches and the selected text size. A little deeper than the
/// icon's face, so it stands out from the window, in Light and Dark Mode.
extension Color {
    static let emebalClay = Color(red: 0xC4 / 255, green: 0x9A / 255, blue: 0x62 / 255)
    static let emebalClayPressed = Color(red: 0xAE / 255, green: 0x85 / 255, blue: 0x4E / 255)
    /// Text on clay: the dark brown of the icon's wedges, about 7:1 on clay.
    static let emebalOnClay = Color(red: 0x24 / 255, green: 0x16 / 255, blue: 0x0B / 255)
}

/// Emebal's clay, with dark brown text.
struct ClayButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color.emebalOnClay)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(
                configuration.isPressed ? Color.emebalClayPressed : Color.emebalClay,
                in: RoundedRectangle(cornerRadius: 7)
            )
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Rectangle())
    }
}
