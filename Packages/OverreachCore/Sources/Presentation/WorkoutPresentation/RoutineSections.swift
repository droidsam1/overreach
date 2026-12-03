import Analytics
import Domain
import Foundation
import PresentationKit

/// A group of routines in Train, from the ones in use now to the ones left behind.
public struct RoutineSection: Identifiable, Hashable, Sendable {
    public enum Kind: String, Hashable, Sendable {
        /// The running block's routines, or the rotation the athlete follows without a plan.
        case current
        /// Routines of a block that starts later.
        case upcoming
        /// Everything else, most recently done first.
        case other
        /// Routines not done for a while, folded away when there are others.
        case dormant
    }

    public let id: String
    public let kind: Kind
    /// "This block", "Coming up: Hypertrophy", "Other routines"
    public let title: String
    /// "Strength · week 2 of 6", "Starts 12 Jan"
    public let detail: String?
    public let rows: [RoutineRow]
    /// Folded at first: routines that are not part of what the athlete trains now.
    public let startsCollapsed: Bool
}

/// Sorts routines into sections (issue: routines in use vs. routines from earlier blocks). It only reads what the
/// athlete already declared (blocks) or follows (rotation, ADR-0033) and when each routine was last done: no
/// evidence claim, no stored state.
enum RoutineSections {
    /// A routine not done for this long goes under "Not used lately" when nothing marks it as current.
    static let dormantAfterDays = 42

    struct Input {
        var routines: [Routine]
        var blocks: [TrainingBlock]
        /// Completed sessions, oldest first or in any order.
        var sessions: [StrengthSession]
        /// The routine the running block has next, when a plan runs.
        var planNext: UUID?
        /// "Strength · week 2 of 6" for the running block.
        var planDetail: String?
        var today: CalendarDay
        var now: Date
    }

    typealias MakeRow = (Routine, _ isNext: Bool, _ lastDone: String) -> RoutineRow

    static func make(_ input: Input, row: MakeRow, format: Format, calendar: Calendar) -> [RoutineSection] {
        let byID = Dictionary(input.routines.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let dates = lastDoneDates(input.sessions)
        let makeRow: (Routine, Bool) -> RoutineRow = { routine, isNext in
            row(routine, isNext, lastDoneText(dates[routine.id], now: input.now, calendar: calendar))
        }
        var sections: [RoutineSection] = []
        if let current = currentSection(input, byID: byID, row: makeRow, calendar: calendar) {
            sections.append(current)
        }
        var placed = Set(sections.flatMap(\.rows).map(\.id))
        sections += upcomingSections(
            input, placed: &placed, row: makeRow, format: format, calendar: calendar
        )
        let rest = input.routines.filter { !placed.contains($0.id) }
        return sections + restSections(rest, dates: dates, inUse: !sections.isEmpty, now: input.now, row: makeRow)
    }

    /// What the athlete trains now: the running block, or else the rotation they follow.
    private static func currentSection(
        _ input: Input, byID: [UUID: Routine], row: (Routine, Bool) -> RoutineRow, calendar: Calendar
    ) -> RoutineSection? {
        let running = PlanSchedule.runningBlock(input.blocks, today: input.today, calendar: calendar)
        let blockRoutines = (running?.routineIDs ?? []).compactMap { byID[$0] }
        // Optional routines follow the scheduled ones; a routine the block also schedules is not optional.
        var seenOptional = Set(blockRoutines.map(\.id))
        let optionalRoutines = (running?.optionalRoutineIDs ?? []).compactMap { byID[$0] }
            .filter { seenOptional.insert($0.id).inserted }
        if !blockRoutines.isEmpty || !optionalRoutines.isEmpty {
            let optionalRows = optionalRoutines.map { routine -> RoutineRow in
                var optional = row(routine, false)
                optional.isOptional = true
                return optional
            }
            return RoutineSection(
                id: "current", kind: .current, title: L10n.text("This block"), detail: input.planDetail,
                rows: blockRoutines.map { row($0, $0.id == input.planNext) } + optionalRows, startsCollapsed: false
            )
        }
        guard let rotation = currentRotation(input, calendar: calendar) else { return nil }
        let routines = rotation.order.compactMap { UUID(uuidString: $0.id).flatMap { byID[$0] } }
        guard routines.count >= 2 else { return nil }
        let next = UUID(uuidString: rotation.next.id)
        return RoutineSection(
            id: "current", kind: .current, title: L10n.text("Your rotation"),
            detail: L10n.text("The order you have been following"),
            rows: routines.map { row($0, $0.id == next) }, startsCollapsed: false
        )
    }

    /// Blocks still to come, in order, each with the routines it adds.
    private static func upcomingSections(
        _ input: Input, placed: inout Set<UUID>, row: (Routine, Bool) -> RoutineRow, format: Format,
        calendar: Calendar
    ) -> [RoutineSection] {
        let byID = Dictionary(input.routines.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let upcoming = input.blocks.filter { $0.isDeclared && $0.start > input.today }.sorted { $0.start < $1.start }
        var sections: [RoutineSection] = []
        for block in upcoming {
            let routines = block.routineIDs.compactMap { byID[$0] }.filter { !placed.contains($0.id) }
            guard !routines.isEmpty else { continue }
            placed.formUnion(routines.map(\.id))
            let starts = block.start.startDate(in: calendar)
                .formatted(.dateTime.day().month(.abbreviated).locale(format.locale))
            sections.append(RoutineSection(
                id: "upcoming-\(block.start)", kind: .upcoming,
                title: L10n.format("Coming up: {1}", block.name ?? block.focus.displayName),
                detail: L10n.format("Starts {1}", starts), rows: routines.map { row($0, false) },
                startsCollapsed: false
            ))
        }
        return sections
    }

    /// The routines in no block or rotation, most recently done first; never done (often just created) first.
    private static func restSections(
        _ routines: [Routine], dates: [UUID: Date], inUse: Bool, now: Date, row: (Routine, Bool) -> RoutineRow
    ) -> [RoutineSection] {
        guard !routines.isEmpty else { return [] }
        let rest = routines.sorted { lhs, rhs in
            switch (dates[lhs.id], dates[rhs.id]) {
            case let (left?, right?): left > right
            case (nil, _?): true
            case (_?, nil): false
            case (nil, nil): lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
        }
        if inUse {
            return [RoutineSection(
                id: "other", kind: .other, title: L10n.format("Other routines ({1})", rest.count),
                detail: L10n.text("Earlier blocks and routines outside your plan"),
                rows: rest.map { row($0, false) }, startsCollapsed: true
            )]
        }
        // Nothing planned or followed: recent routines up front, old ones folded away.
        let since = now.addingTimeInterval(-Double(dormantAfterDays) * 86_400)
        let dormant = rest.filter { dates[$0.id].map { $0 < since } ?? false }
        let recent = rest.filter { routine in !dormant.contains { $0.id == routine.id } }
        var sections: [RoutineSection] = []
        if !recent.isEmpty {
            sections.append(RoutineSection(
                id: "other", kind: .other, title: L10n.text("Routines"), detail: nil,
                rows: recent.map { row($0, false) }, startsCollapsed: false
            ))
        }
        if !dormant.isEmpty {
            sections.append(RoutineSection(
                id: "dormant", kind: .dormant,
                title: recent.isEmpty ? L10n.text("Routines") : L10n.format("Not used lately ({1})", dormant.count),
                detail: nil, rows: dormant.map { row($0, false) }, startsCollapsed: !recent.isEmpty
            ))
        }
        return sections
    }

    /// The rotation followed lately: detected from recent sessions only, so an order abandoned months ago does not
    /// come back as current.
    private static func currentRotation(_ input: Input, calendar: Calendar) -> SessionRotation? {
        let since = input.now.addingTimeInterval(-Double(dormantAfterDays) * 86_400)
        let recent = input.sessions.filter { $0.startedAt >= since }
        guard !recent.isEmpty else { return nil }
        return SessionRotation.detect(in: recent, calendar: calendar)
    }

    private static func lastDoneDates(_ sessions: [StrengthSession]) -> [UUID: Date] {
        var dates: [UUID: Date] = [:]
        for session in sessions where !session.entries.isEmpty {
            guard let id = session.routineID else { continue }
            dates[id] = max(dates[id] ?? .distantPast, session.startedAt)
        }
        return dates
    }

    static func lastDoneText(_ date: Date?, now: Date, calendar: Calendar) -> String {
        guard let date else { return L10n.text("Not done yet") }
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)
        ).day ?? 0
        switch days {
        case ...0: return L10n.text("Done today")
        case 1: return L10n.text("Done yesterday")
        case 2..<14: return L10n.format("Done {1} days ago", days)
        case 14..<60: return L10n.format("Done {1} weeks ago", days / 7)
        default: return L10n.format("Done {1} months ago", days / 30)
        }
    }
}
