import SwiftUI

/// The one primary button: a filled tile with the label drawn on the fill. The fill is a status tone's accent
/// (`init(tone:)`), an activity colour (`init(activity:)`) or, by default, the neutral tint. Text on the fill passes
/// 4.5:1 in both appearances. Wraps long text; at least 50 pt high (docs/design/today-visual.md).
public struct PrimaryButtonStyle: ButtonStyle {
    private enum Fill {
        case neutral
        case tone(StatusTone)
        case activity(ActivityKind)
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    private let fill: Fill

    /// Neutral: the app tint (near-black in light, near-white in dark) with text of the opposite luminance.
    public init() { fill = .neutral }
    public init(tone: StatusTone) { fill = .tone(tone) }
    public init(activity: ActivityKind) { fill = .activity(activity) }

    private var background: Color {
        switch fill {
        case .neutral: .accentColor
        case .tone(let tone): tone.accent
        case .activity(let kind): kind.color
        }
    }

    private var foreground: Color {
        switch fill {
        case .neutral: colorScheme == .dark ? .black : .white
        case .tone(let tone): tone.onAccent
        case .activity: Color(light: 0xFFFFFF, dark: 0x0E1013)
        }
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.bold())
            .foregroundColor(foreground)
            .foregroundStyle(foreground)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Spacing.medium)
            .padding(.vertical, Spacing.small)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background {
                background
                    .overlay {
                        if configuration.isPressed { foreground.opacity(0.2) }
                    }
            }
            .clipShape(.rect(cornerRadius: Radius.tile))
            .contentShape(.rect(cornerRadius: Radius.tile))
            .opacity(isEnabled ? 1 : 0.5)
    }
}

/// The one secondary button, for an action of the same weight as the primary one: transparent, a 1.5 pt neutral
/// border, same radius and height, primary text.
public struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.primary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Spacing.medium)
            .padding(.vertical, Spacing.small)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(configuration.isPressed ? Color.primary.opacity(0.08) : Color.clear)
            .clipShape(.rect(cornerRadius: Radius.tile))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.tile)
                    .strokeBorder(Color(light: 0xD1D5DB, dark: 0x374151), lineWidth: 1.5)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect(cornerRadius: Radius.tile))
            .opacity(isEnabled ? 1 : 0.5)
    }
}
