import DesignSystem
import Domain
import PresentationKit
import SwiftUI
import TodayPresentation

extension TodayView {
    var todayWeekCard: some View {
        TodayWeekCard(
            week: model.yourWeek, strength: model.scheduledStrengthToday,
            runs: model.scheduledRunsToday, extras: model.optionalRoutineExtras, cardio: model.recordedCardioThisWeek,
            openStrength: onOpenTrain, openRun: { showsRun = true },
            reviewPlanned: { onReviewPlannedOccurrence?($0) },
            reviewCompleted: { onReviewCompletedSession?($0) },
            startExtra: startOptionalRoutine, cycleLine: model.cycleWeekLine
        )
    }

    var header: some View {
        Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
            .font(.title3.weight(.semibold))
            .foregroundStyle(.primary)
            .accessibilityAddTraits(.isHeader)
    }

    /// The link row block: the tiles, with the hints about sections that just unlocked inside it.
    var linkRow: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            ForEach(model.newSectionHints, id: \.self) { hint in
                Text(hint).font(.subheadline).foregroundStyle(.secondary)
            }
            linkTiles
        }
    }

    private var linkTiles: some View {
        let links = model.links
        let columns = typeSize.isAccessibilitySize ? 2 : links.count
        return LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.small), count: columns),
            spacing: Spacing.small
        ) {
            ForEach(links, id: \.self) { link in
                switch link {
                case .why:
                    Button { showsWhy = true } label: {
                        LinkTile(title: "Why", symbolName: Symbols.why)
                    }
                case .otherOptions:
                    Button { showsOptions = true } label: {
                        LinkTile(title: "Options", symbolName: Symbols.options)
                    }
                case .recovery:
                    Button(action: onOpenRecovery) {
                        LinkTile(title: "Recovery", symbolName: Symbols.recovery)
                    }
                case .history:
                    Button(action: onOpenHistory) {
                        LinkTile(title: "History", symbolName: Symbols.history)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }
}
