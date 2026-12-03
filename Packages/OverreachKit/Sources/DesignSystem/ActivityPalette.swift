import SwiftUI

/// The kinds of activity that have a colour. A display kind, not a domain type: callers map their own activities
/// to it. Every colour here belongs to exactly one activity; no state tone reuses it (`docs/design/today-visual.md`).
public enum ActivityKind: Sendable, CaseIterable {
    case strength
    case run
    /// Walking and steps.
    case walk
    /// Rest and sleep.
    case rest

    /// Marker, bar, icon and text colour of the activity.
    public var color: Color { Color(light: accentHex.light, dark: accentHex.dark) }
    /// Card tint of a done day of this activity.
    public var surface: Color { Color(light: surfaceHex.light, dark: surfaceHex.dark) }
    /// Card outline of a done day of this activity.
    public var border: Color { Color(light: borderHex.light, dark: borderHex.dark) }

    // Hex pairs (light, dark). White text on the light accents and 0E1013 on the dark ones pass 4.5:1.
    var accentHex: (light: UInt32, dark: UInt32) {
        switch self {
        case .strength: (0x6D28D9, 0xA78BFA)
        case .run: (0x1D5FC4, 0x5AA9FF)
        case .walk: (0xBE185D, 0xF472B6)
        case .rest: (0x0F766E, 0x2DD4BF)
        }
    }

    var surfaceHex: (light: UInt32, dark: UInt32) {
        switch self {
        case .strength: (0xEEE9FD, 0x1E1836)
        case .run: (0xE8F0FC, 0x0F1E33)
        case .walk: (0xFCE7F3, 0x2A1424)
        case .rest: (0xE0F5F2, 0x0F2624)
        }
    }

    var borderHex: (light: UInt32, dark: UInt32) {
        switch self {
        case .strength: (0xCFC2F6, 0x3A2E66)
        case .run: (0xB5CDF2, 0x1E3F66)
        case .walk: (0xF5B8D9, 0x5C2A4A)
        case .rest: (0xA7DDD5, 0x1E4F4A)
        }
    }
}

/// Named colours of the activity palette, for call sites that draw one activity.
public enum ActivityPalette {
    public static let strength = ActivityKind.strength.color
    public static let run = ActivityKind.run.color
    /// Walking and steps.
    public static let walk = ActivityKind.walk.color
    public static let rest = ActivityKind.rest.color
    /// Sleep shares the rest colour.
    public static let sleep = ActivityKind.rest.color
}
