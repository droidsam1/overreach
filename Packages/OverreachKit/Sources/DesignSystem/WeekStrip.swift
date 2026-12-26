import SwiftUI

/// What one day of the week strip shows. A display kind, not a domain type: the caller maps its own days to it.
public enum WeekDayKind: Sendable, CaseIterable {
    case strengthDone
    case runDone
    case cardioDone
    case restLogged
    case restImplied
    case missed
    case plannedStrength
    case plannedRun
    case plannedOptionalStrength
    case plannedOptionalRun
    /// Nothing done or planned.
    case empty

    var color: Color {
        switch self {
        case .strengthDone, .plannedStrength, .plannedOptionalStrength: ActivityPalette.strength
        case .runDone, .plannedRun, .plannedOptionalRun: ActivityPalette.run
        case .restLogged: ActivityPalette.rest
        case .cardioDone: Color.primary
        case .restImplied, .missed: Color.secondary
        case .empty: Color.secondary
        }
    }

    /// Every colour comes with a symbol; empty days have none.
    var symbolName: String? {
        switch self {
        case .strengthDone, .plannedStrength, .plannedOptionalStrength: Symbols.strength
        case .runDone, .plannedRun, .plannedOptionalRun: Symbols.run
        case .restLogged: Symbols.rest
        case .cardioDone: Symbols.cardio
        case .restImplied, .missed: nil
        case .empty: nil
        }
    }

    var isFilled: Bool { self == .strengthDone || self == .runDone || self == .cardioDone }
    var isOptional: Bool { self == .plannedOptionalStrength || self == .plannedOptionalRun }
    var isMissed: Bool { self == .missed }
    var isImpliedRest: Bool { self == .restImplied }
    var isEmpty: Bool { self == .empty }
}

/// One cell of the strip. `accessibilityLabel` is the whole sentence, such as "Tuesday: run done".
public struct WeekDay: Identifiable, Sendable {
    public let id: Int
    public let initial: String
    public let kind: WeekDayKind
    public let isToday: Bool
    public let accessibilityLabel: String
    /// A small dot under the circle: a day that suits an easy run. It adds no block and no new circle kind.
    public let marksRunWindow: Bool
    public let recordedActivitySymbols: [String]

    /// A planned or logged-rest symbol stays visible alongside any workouts that were recorded.
    var displaySymbols: [String] {
        let recorded = recordedActivitySymbols
        guard let status = kind.symbolName, recorded.isEmpty || !kind.isFilled else { return recorded }
        return recorded.contains(status) ? recorded : [status] + recorded
    }

    public init(
        id: Int, initial: String, kind: WeekDayKind, accessibilityLabel: String, isToday: Bool = false,
        marksRunWindow: Bool = false, recordedActivitySymbols: [String] = []
    ) {
        self.id = id
        self.initial = initial
        self.kind = kind
        self.isToday = isToday
        self.marksRunWindow = marksRunWindow
        self.recordedActivitySymbols = recordedActivitySymbols
        self.accessibilityLabel = accessibilityLabel
    }
}

/// Seven day cells: weekday initial over a circle that shows what was done or is planned. Display values only.
public struct WeekStrip: View {
    private let days: [WeekDay]

    public init(days: [WeekDay]) {
        self.days = days
    }

    public var body: some View {
        HStack(spacing: 0) {
            ForEach(days) { day in
                DayCell(day: day)
                    .frame(width: 44)
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(day.accessibilityLabel)
                    .accessibilityIdentifier(["week.strip.day", String(day.id)].joined(separator: "."))
            }
        }
    }
}

private struct DayCell: View {
    let day: WeekDay
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .body) private var diameter: CGFloat = 34

    var body: some View {
        let kind = day.kind
        VStack(spacing: Spacing.xSmall) {
            Text(verbatim: day.initial)
                .font(.body.weight(.bold))
                .accessibilityHidden(true)
                .accessibilityIdentifier(["week.strip.initial", String(day.id)].joined(separator: "."))
                .foregroundStyle(colorScheme == .dark ? Color.white : Color.black)
            // Shrinks to the cell's width so seven days still fit at accessibility text sizes.
            circle
                .frame(maxWidth: min(diameter, 34), maxHeight: min(diameter, 34))
                .aspectRatio(1, contentMode: .fit)
            Circle()
                .fill(day.marksRunWindow ? ActivityPalette.run : Color.clear)
                .frame(width: 5, height: 5)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 48)
    }

    @ViewBuilder private var circle: some View {
        let kind = day.kind
        ZStack {
            if day.isToday { Circle().strokeBorder(Color.primary.opacity(0.35), lineWidth: 3).padding(-4) }
            if kind.isFilled {
                Circle().fill(kind.color)
            } else if kind == .empty {
                Circle().fill(kind.color).frame(width: 4, height: 4)
            } else if kind.isOptional {
                Circle().strokeBorder(kind.color, style: StrokeStyle(lineWidth: 2, dash: [3, 2]))
            } else if kind.isMissed {
                Circle().strokeBorder(kind.color, lineWidth: 1.5)
            } else if kind.isImpliedRest {
                Circle().strokeBorder(kind.color, lineWidth: 1)
            } else {
                Circle().strokeBorder(kind.color, lineWidth: 2)
            }
            activityIcons
        }
    }

    @ViewBuilder private var activityIcons: some View {
        let symbols = day.displaySymbols
        switch symbols.count {
        case 0:
            EmptyView()
        case 1:
            icons(symbols, font: .caption.weight(.semibold))
        case 2:
            icons(symbols, font: .caption2.weight(.semibold))
        default:
            VStack(spacing: 1) {
                icons(Array(symbols.prefix(2)), font: .caption2.weight(.semibold))
                icons(Array(symbols.dropFirst(2)), font: .caption2.weight(.semibold))
            }
        }
    }

    private func icons(_ symbols: [String], font: Font) -> some View {
        HStack(spacing: 1) {
            ForEach(symbols, id: \.self) { symbol in
                Image(systemName: symbol)
                    .font(font)
                    .foregroundStyle(iconColor(for: symbol))
            }
        }
        .accessibilityHidden(true)
    }

    private func iconColor(for symbol: String) -> Color {
        let kind = day.kind
        if kind.isFilled { return StatusTone.positive.onAccent }
        guard symbol == kind.symbolName else { return .primary }
        return kind.color
    }
}

#Preview("Week, light") {
    WeekStrip(days: previewDays).padding().preferredColorScheme(.light)
}

#Preview("Week, dark") {
    WeekStrip(days: previewDays).padding().preferredColorScheme(.dark)
}

#Preview("Accessibility size") {
    WeekStrip(days: previewDays).padding().environment(\.dynamicTypeSize, .accessibility3)
}

private let previewDays: [WeekDay] = [
    .init(id: 0, initial: "M", kind: .strengthDone, accessibilityLabel: "Monday: strength done"),
    .init(id: 1, initial: "T", kind: .runDone, accessibilityLabel: "Tuesday: run done"),
    .init(id: 2, initial: "W", kind: .restLogged, accessibilityLabel: "Wednesday: rest logged"),
    .init(id: 3, initial: "T", kind: .plannedRun, accessibilityLabel: "Thursday, today: planned run", isToday: true),
    .init(id: 4, initial: "F", kind: .plannedStrength, accessibilityLabel: "Friday: strength planned"),
    .init(id: 5, initial: "S", kind: .plannedRun, accessibilityLabel: "Saturday: run planned"),
    .init(id: 6, initial: "S", kind: .plannedOptionalRun, accessibilityLabel: "Sunday: optional run"),
]
