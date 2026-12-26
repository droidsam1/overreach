import SwiftUI

/// The run on a day whose circle shows the lift: filled = done, solid ring = required, dashed ring = optional.
public enum WeekRunBadgeKind: Sendable, CaseIterable {
    case done, pending, optional, missed
}

struct WeekRunBadgeView: View {
    let kind: WeekRunBadgeKind
    @ScaledMetric(relativeTo: .body) private var diameter: CGFloat = 16

    var body: some View {
        ZStack {
            Circle().fill(.background)
            switch kind {
            case .done: Circle().fill(ActivityPalette.run)
            case .pending: Circle().strokeBorder(ActivityPalette.run, lineWidth: 1.5)
            case .optional:
                Circle().strokeBorder(ActivityPalette.run, style: StrokeStyle(lineWidth: 1.5, dash: [2, 1.5]))
            case .missed: Circle().strokeBorder(Color.secondary, lineWidth: 1)
            }
            Image(systemName: Symbols.run)
                .font(.system(size: min(diameter, 24) * 0.55, weight: .bold))
                .foregroundStyle(iconColor)
        }
        .frame(width: min(diameter, 24), height: min(diameter, 24))
        .accessibilityHidden(true)
    }

    private var iconColor: Color {
        switch kind {
        case .done: StatusTone.positive.onAccent
        case .pending: ActivityPalette.run
        case .optional: ActivityPalette.run.opacity(0.6)
        case .missed: Color.secondary
        }
    }
}
