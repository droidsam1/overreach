import DesignSystem
import Domain
import DomainDisplay
import PresentationKit
import SwiftUI
import TodayPresentation

/// The "Your week" card of Today (`docs/design/today-visual.md`, ADR-0042): the week strip and its progress, then
/// today's session. Without a week it shows only today's session rows in the same card style.
struct TodayWeekCard: View {
    let week: TodayWeek?
    let strength: ScheduledTrainingRow?
    let runs: [ScheduledTrainingRow]
    var extras: [OptionalRoutineExtra] = []
    var cardio: [CardioActivitySummary] = []
    let openStrength: () -> Void
    let openRun: () -> Void
    var reviewPlanned: (TodayPlannedOccurrence) -> Void = { _ in }
    var reviewCompleted: (TodayCompletedSession.Reference) -> Void = { _ in }
    var startExtra: (Routine) -> Void = { _ in }
    /// The period day or predicted range; no day is marked in the strip.
    var cycleLine: String?

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var selectedDay: WeekDayDetail?

    @ViewBuilder private var cycleText: some View {
        if let cycleLine { Text(verbatim: cycleLine).font(.subheadline).foregroundStyle(.primary) }
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                if week == nil { cycleText }
                if let week {
                    header(week)
                    WeekStrip(days: week.days.map(Self.day)) { index in
                        selectedDay = week.days[index].detail
                    }
                    progress(week)
                    cycleText
                    ForEach(week.completedSessions) { session in
                        Button { reviewCompleted(session.reference) } label: {
                            completedSessionRow(session)
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                    }
                    if !week.otherPlannedOccurrences.isEmpty {
                        SectionHeader(Text("Other planned workouts"))
                        ForEach(week.otherPlannedOccurrences) { occurrence in
                            Button { reviewPlanned(occurrence) } label: {
                                plannedOccurrenceRow(occurrence)
                            }
                            .buttonStyle(.plain)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    if let session = week.session {
                        Divider()
                        sessionRow(
                            Row(kind: session.kind, title: session.title, detail: session.detail,
                                originalTitle: session.originalTitle, tag: session.tag,
                                occurrence: session.occurrence),
                            action: reviewAction(
                                for: session.occurrence, fallback: session.kind == .run ? openRun : openStrength
                            )
                        )
                    }
                } else {
                    plainRows
                }
                if !cardio.isEmpty {
                    if week == nil {
                        SectionHeader(Text("Your week"), font: .title3.weight(.semibold))
                    } else {
                        Divider()
                    }
                    ForEach(cardio) { activity in
                        CardioActivityRow(activity: activity, showsDisclosureIndicator: true)
                            .buttonStyle(.plain)
                    }
                }
                if !extras.isEmpty {
                    if week != nil || strength != nil || !runs.isEmpty || !cardio.isEmpty { Divider() }
                    ForEach(extras) { extra in extraRow(extra) }
                }
            }
        }
        .sheet(item: $selectedDay) { day in
            WeekDayDetailsView(title: day.title, rows: day.activities.map { "\($0.title) · \($0.state)" })
        }
    }

    private func completedSessionRow(_ session: TodayCompletedSession) -> some View {
        HStack(spacing: Spacing.small + Spacing.xSmall) {
            HStack(spacing: 2) {
                ForEach(session.recordedSports, id: \.self) { sport in
                    Image(systemName: sport.symbolName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(sport == .running ? ActivityPalette.run : ActivityPalette.strength)
                }
            }
            .frame(minWidth: 36, minHeight: 36)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(session.recordedSports.map(\.accessibilityName).formatted(.list(type: .and)))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: session.title).font(.headline)
                Text(verbatim: session.date).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: Spacing.small)
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
    }

    private func plannedOccurrenceRow(_ occurrence: TodayPlannedOccurrence) -> some View {
        let isRun: Bool = if case .run = occurrence.reference { true } else { false }
        let color = isRun ? ActivityPalette.run : ActivityPalette.strength
        return HStack(spacing: Spacing.small + Spacing.xSmall) {
            IconTile(symbolName: isRun ? Symbols.run : Symbols.strength, color: color)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: occurrence.title).font(.headline)
                Text(verbatim: occurrence.date).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: Spacing.small)
            Text("Planned").font(.caption.weight(.semibold)).foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
    }

    /// An optional extra of the block: secondary in look, never the day's main session.
    private func extraRow(_ extra: OptionalRoutineExtra) -> some View {
        Button { startExtra(extra.routine) } label: {
            HStack(spacing: Spacing.small + Spacing.xSmall) {
                IconTile(symbolName: Symbols.rest, color: .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: extra.title).font(.subheadline.weight(.semibold))
                    Text(verbatim: extra.detail).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: Spacing.small)
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    /// Today's rows without the week: the planned strength session and runs.
    @ViewBuilder private var plainRows: some View {
        if let strength {
            sessionRow(
                Row(kind: .strength, title: strength.title, detail: strength.status, occurrence: strength.occurrence),
                action: reviewAction(for: strength.occurrence, fallback: openStrength)
            )
        }
        ForEach(runs) { run in
            sessionRow(
                Row(kind: .run, title: run.title, detail: run.status, occurrence: run.occurrence),
                action: reviewAction(for: run.occurrence, fallback: openRun)
            )
        }
    }

    private func header(_ week: TodayWeek) -> some View {
        SectionHeader(Text("Your week"), font: .title3.weight(.semibold)) {
            if let block = week.blockTitle {
                Text(verbatim: block).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    /// The bar and its summary are read once, as the summary; the days follow one by one.
    private func progress(_ week: TodayWeek) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            ProgressBar(
                segments: [
                    .init(fraction: week.strengthSegment, color: ActivityPalette.strength),
                    .init(fraction: week.runSegment, color: ActivityPalette.run),
                ],
                accessibilityLabel: week.summary, accessibilityValue: ""
            )
            .accessibilityHidden(true)
            Text(verbatim: week.summary)
                .font(.subheadline)
                .foregroundStyle(Color.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("today.week.progress.summary")
    }

    private struct Row {
        let kind: TodayWeek.SessionKind
        let title: String
        let detail: String?
        var originalTitle: String?
        var tag: TodayWeek.SessionTag = .today
        var occurrence: TodayPlannedOccurrence?
    }

    private func sessionRow(_ row: Row, action: @escaping () -> Void) -> some View {
        let (kind, title, detail, originalTitle, tag) = (row.kind, row.title, row.detail, row.originalTitle, row.tag)
        let color = kind == .run ? ActivityPalette.run : ActivityPalette.strength
        return Button(action: action) {
            HStack(spacing: Spacing.small + Spacing.xSmall) {
                IconTile(symbolName: kind == .run ? Symbols.run : Symbols.strength, color: color)
                // At accessibility text sizes the tag moves under the text, which keeps the width.
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        sessionText(title: title, detail: detail, originalTitle: originalTitle)
                        tagLabel(tag, color: color)
                    }
                    Spacer(minLength: 0)
                } else {
                    sessionText(title: title, detail: detail, originalTitle: originalTitle)
                    Spacer(minLength: Spacing.small)
                    tagLabel(tag, color: color)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private func reviewAction(
        for occurrence: TodayPlannedOccurrence?, fallback: @escaping () -> Void
    ) -> () -> Void {
        guard let occurrence else { return fallback }
        return { reviewPlanned(occurrence) }
    }

    /// VoiceOver cannot hear the strikethrough, so the replaced session is read as "Planned: …".
    private func sessionText(title: String, detail: String?, originalTitle: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let originalTitle {
                Text(verbatim: originalTitle).font(.caption).foregroundStyle(.secondary).strikethrough()
                    .accessibilityLabel(L10n.format("Planned: {1}", originalTitle))
            }
            Text(verbatim: title).font(.headline)
            if let detail {
                Text(verbatim: detail).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private func tagLabel(_ tag: TodayWeek.SessionTag, color: Color) -> some View {
        Group {
            switch tag {
            case .today: Text("Today")
            case .adjusted: Text("Adjusted")
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(color)
        .padding(.horizontal, Spacing.small)
        .padding(.vertical, Spacing.xSmall)
        .background(color.opacity(0.15), in: .capsule)
    }

    static func day(_ cell: TodayWeek.DayCell) -> WeekDay {
        let kind = WeekDayKind(cell.state, isToday: cell.isToday)
        return WeekDay(
            id: cell.id.hashValue, initial: cell.label, kind: kind, accessibilityLabel: cell.accessibilityLabel,
            isToday: cell.isToday,
            marksRunWindow: cell.hasRunWindow,
            recordedActivitySymbols: cell.recordedSports.map(\.symbolName),
            runBadge: cell.runBadge.map(WeekRunBadgeKind.init)
        )
    }
}
