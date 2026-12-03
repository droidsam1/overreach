import DesignSystem
import Domain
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
    let openStrength: () -> Void
    let openRun: () -> Void
    var startExtra: (Routine) -> Void = { _ in }

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                if let week {
                    header(week)
                    WeekStrip(days: week.days.map(Self.day))
                    progress(week)
                    if let session = week.session {
                        Divider()
                        sessionRow(
                            Row(kind: session.kind, title: session.title, detail: session.detail,
                                originalTitle: session.originalTitle, tag: session.tag),
                            action: session.kind == .run ? openRun : openStrength
                        )
                    }
                } else {
                    plainRows
                }
                if !extras.isEmpty {
                    if week != nil || strength != nil || !runs.isEmpty { Divider() }
                    ForEach(extras) { extra in extraRow(extra) }
                }
            }
        }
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
            sessionRow(Row(kind: .strength, title: strength.title, detail: strength.status), action: openStrength)
        }
        ForEach(runs) { run in
            sessionRow(Row(kind: .run, title: run.title, detail: run.status), action: openRun)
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
            Text(verbatim: week.summary).font(.footnote).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private struct Row {
        let kind: TodayWeek.SessionKind
        let title: String
        let detail: String?
        var originalTitle: String?
        var tag: TodayWeek.SessionTag = .today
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
        let kind: WeekDayKind = switch cell.kind {
        case .strength, .both: .strengthDone
        case .run: .runDone
        case .restLogged: .restLogged
        case .planned: cell.isToday ? .today : .plannedStrength
        case .nothing: cell.isToday ? .today : .empty
        }
        return WeekDay(
            id: cell.id.hashValue, initial: cell.label, kind: kind, accessibilityLabel: cell.accessibilityLabel,
            marksRunWindow: cell.hasRunWindow
        )
    }
}
