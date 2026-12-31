import SwiftUI

/// One day of a month grid: the day number inside a progress ring, with a strength and a run marker below.
/// Takes display values only; what they mean is decided by the caller's model.
public struct CalendarDayView: View {
    /// A day marked by shape, never by a status colour: solid for recorded, dashed for estimated, dotted
    /// for a second kind of estimate.
    public enum Outline: Sendable {
        case filled
        case dashed
        case dotted
    }

    private let outline: Outline?
    private let showsDash: Bool
    private let mark: String?
    private let number: String
    private let ringFraction: Double?
    private let showsStrength: Bool
    private let showsRun: Bool
    private let isToday: Bool
    private let isFuture: Bool
    private let isSelected: Bool
    private let isRest: Bool
    private let cardioSymbols: [String]

    @ScaledMetric(relativeTo: .body) private var ringSize: CGFloat = 34
    @ScaledMetric(relativeTo: .caption2) private var markerSize: CGFloat = 7

    /// - Parameter ringFraction: 0…1, or `nil` for no ring.
    /// - Parameter showsDash: a small dash under the number, for any other entry of the day.
    /// - Parameter mark: a letter under the number, so a marked day does not rest on its outline alone.
    public init(
        number: String, ringFraction: Double?, showsStrength: Bool, showsRun: Bool,
        isToday: Bool, isFuture: Bool, isSelected: Bool, isRest: Bool = false, cardioSymbols: [String] = [],
        outline: Outline? = nil, showsDash: Bool = false,
        mark: String? = nil
    ) {
        self.mark = mark
        self.outline = outline
        self.showsDash = showsDash
        self.number = number
        self.ringFraction = ringFraction
        self.showsStrength = showsStrength
        self.showsRun = showsRun
        self.isToday = isToday
        self.isFuture = isFuture
        self.isSelected = isSelected
        self.isRest = isRest
        self.cardioSymbols = cardioSymbols
    }

    public var body: some View {
        VStack(spacing: 3) {
            ZStack {
                if isSelected {
                    Circle().fill(Color.accentColor.opacity(0.18))
                }
                if let ringFraction {
                    Circle()
                        .stroke(ActivityPalette.walk.opacity(0.15), lineWidth: 3)
                    Circle()
                        .trim(from: 0, to: ringFraction)
                        .stroke(ActivityPalette.walk, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                if outline == .filled {
                    Circle().fill(Color.primary)
                } else if outline == .dashed {
                    Circle().strokeBorder(Color.primary, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                } else if outline == .dotted {
                    Circle().strokeBorder(
                        Color.primary, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 4])
                    )
                }
                Text(number)
                    .font(.callout.weight(isToday ? .bold : .regular))
                    .monospacedDigit()
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)
                    .foregroundStyle(numberStyle)
                    .padding(4)
            }
            .frame(width: min(ringSize, 38), height: min(ringSize, 38))
            .overlay {
                if isSelected {
                    Circle().strokeBorder(Color.primary.opacity(0.7), lineWidth: 1).padding(-2)
                } else if isToday {
                    Circle().strokeBorder(Color.accentColor, lineWidth: 1).padding(-2)
                }
            }
            ViewThatFits(in: .horizontal) {
                activityMarkers(size: min(markerSize, 9))
                activityMarkers(size: 6)
            }
            .overlay {
                HStack(spacing: 2) {
                    if let mark {
                        Text(verbatim: mark).font(.system(size: 10, weight: .bold)).fixedSize()
                    }
                    if showsDash { Capsule().fill(Color.primary).frame(width: 10, height: 2) }
                }
            }
            .accessibilityHidden(true)
        }
        .padding(.vertical, Spacing.xSmall)
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(.rect)
    }

    private var numberStyle: AnyShapeStyle {
        if outline == .filled { return AnyShapeStyle(.background) }
        return AnyShapeStyle(isFuture ? HierarchicalShapeStyle.secondary : .primary)
    }

    private func activityMarkers(size marker: CGFloat) -> some View {
        HStack(spacing: 2) {
            RoundedRectangle(cornerRadius: 1).fill(ActivityPalette.strength)
                .frame(width: marker, height: marker)
                .opacity(showsStrength ? 1 : 0)
            Circle().fill(ActivityPalette.run)
                .frame(width: marker, height: marker)
                .opacity(showsRun ? 1 : 0)
            ForEach(cardioSymbols, id: \.self) { symbol in
                Image(systemName: symbol)
                    .font(.system(size: marker, weight: .semibold))
                    .frame(width: marker + 2, height: marker)
                    .foregroundStyle(.secondary)
            }
            if isRest {
                Image(systemName: "moon.fill").font(.system(size: marker)).foregroundStyle(.secondary)
            }
        }
    }
}

/// A legend entry: a small marker and what it means.
public struct CalendarLegendItem: View {
    public enum Marker {
        case square(Color)
        case dot(Color)
        case symbol(String)
        case ring(Color)
        case dashedCircle(Color)
        case dottedCircle(Color)
    }

    private let marker: Marker
    private let title: LocalizedStringKey

    public init(_ title: LocalizedStringKey, marker: Marker) {
        self.title = title
        self.marker = marker
    }

    public var body: some View {
        Label {
            Text(title)
        } icon: {
            switch marker {
            case .square(let color):
                RoundedRectangle(cornerRadius: 1).fill(color).frame(width: 8, height: 8)
            case .dot(let color):
                Circle().fill(color).frame(width: 8, height: 8)
            case .symbol(let name):
                Image(systemName: name).font(.system(size: 10, weight: .semibold))
            case .ring(let color):
                Circle().trim(from: 0, to: 0.7)
                    .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 11, height: 11)
            case .dashedCircle(let color):
                Circle().strokeBorder(color, style: StrokeStyle(lineWidth: 1.5, dash: [2, 2]))
                    .frame(width: 11, height: 11)
            case .dottedCircle(let color):
                Circle().strokeBorder(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 3]))
                    .frame(width: 11, height: 11)
            }
        }
        .labelStyle(LegendLabelStyle())
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

private struct LegendLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Spacing.xSmall) {
            configuration.icon
            configuration.title
        }
    }
}

/// A number with a caption under it, e.g. "12" over "Sessions".
public struct CompactStat: View {
    private let value: String
    private let label: String

    public init(value: String, label: String) {
        self.value = value
        self.label = label
    }

    public var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .multilineTextAlignment(.center)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
