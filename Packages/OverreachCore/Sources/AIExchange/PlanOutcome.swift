import Domain
import Foundation

/// What the plan looks like once an import is confirmed: every block and run from today on, each marked as new,
/// changed or unchanged, and what the import removes. The preview shows it so the athlete sees the whole result,
/// not only the reply (ADR-0054).
public struct PlanOutcome: Hashable, Sendable {
    public enum Change: String, Codable, Hashable, Sendable { case add, update, remove, keep }

    public struct BlockEntry: Hashable, Sendable {
        public let block: TrainingBlock
        public let change: Change
    }

    public struct RunEntry: Hashable, Sendable {
        public let run: PlannedRun
        public let change: Change
    }

    /// Declared blocks that have not ended, in order, then the blocks the import removes.
    public let blocks: [BlockEntry]
    /// Planned runs from today on, by day, the removed ones among them.
    public let runs: [RunEntry]

    public var hasChanges: Bool {
        blocks.contains { $0.change != .keep } || runs.contains { $0.change != .keep }
    }

    public func count(of change: Change) -> (blocks: Int, runs: Int) {
        (blocks.filter { $0.change == change }.count, runs.filter { $0.change == change }.count)
    }
}

extension PlanImport {
    /// The plan the athlete would have after confirming, compared with `profile`.
    public func outcome(over profile: AthleteProfile?, today: CalendarDay, calendar: Calendar) -> PlanOutcome {
        PlanOutcome(blocks: blockOutcome(over: profile?.declaredBlocks ?? [], today: today, calendar: calendar),
                    runs: runOutcome(over: profile?.goal, today: today))
    }

    private func blockOutcome(
        over stored: [TrainingBlock], today: CalendarDay, calendar: Calendar
    ) -> [PlanOutcome.BlockEntry] {
        let final = applying(to: stored).filter(\.isDeclared)
        let previous = stored.filter(\.isDeclared)
        let current = { (block: TrainingBlock) in block.end(calendar: calendar).map { $0 > today } ?? true }
        let replaced = { (block: TrainingBlock, other: TrainingBlock) in
            block.planKey.map { $0 == other.planKey } ?? (block.start == other.start && block.focus == other.focus)
        }
        let entries = final.filter(current).map { block -> PlanOutcome.BlockEntry in
            if previous.contains(block) { return .init(block: block, change: .keep) }
            let updates = previous.contains { replaced(block, $0) && !final.contains($0) }
            return .init(block: block, change: updates ? .update : .add)
        }
        let removed = previous.filter { old in !final.contains(old) && !final.contains { replaced($0, old) } }
        return entries + removed.map { .init(block: $0, change: .remove) }
    }

    private func runOutcome(over goal: TrainingGoal?, today: CalendarDay) -> [PlanOutcome.RunEntry] {
        let stored = Dictionary(goal?.scheduledRuns.map { ($0.id, $0) } ?? [], uniquingKeysWith: { first, _ in first })
        let final = applying(to: goal)?.scheduledRuns ?? []
        let changed = Dictionary(runs.map { ($0.run.id, $0.action) }, uniquingKeysWith: { _, last in last })
        let kept = final.filter { $0.day >= today }.map { run -> PlanOutcome.RunEntry in
            guard stored[run.id] != run else { return .init(run: run, change: .keep) }
            return .init(run: run, change: changed[run.id] == .add || stored[run.id] == nil ? .add : .update)
        }
        let removed = runs.filter { $0.action == .remove }.map { PlanOutcome.RunEntry(run: $0.run, change: .remove) }
        return (kept + removed).sorted {
            ($0.run.day, $0.run.id.uuidString) < ($1.run.day, $1.run.id.uuidString)
        }
    }
}

extension PlanImporter {
    /// A request for the AI when the previewed result is not what the athlete wanted: their note, the plan the reply
    /// would leave and what it would remove, and a request for the whole plan again in `replace` mode, so the next
    /// reply does not depend on what is stored. English, for the AI.
    public static func revisionPrompt(
        note: String, outcome: PlanOutcome, routineNames: [UUID: String], exerciseNames: [UUID: String] = [:],
        extendsPlan: Bool
    ) -> String {
        let kept = outcome.blocks.filter { $0.change != .remove }
        let runs = outcome.runs.filter { $0.change != .remove }
        let removed = outcome.blocks.filter { $0.change == .remove }.map { "- block " + summary(of: $0.block) }
            + outcome.runs.filter { $0.change == .remove }.map { "- run " + summary(of: $0.run) }
        let shared = RevisionPlan(
            blocks: kept.map { entry in
                ContextPackBuilder.block(entry.block, routineNames: routineNames, exerciseName: { exerciseNames[$0] })
            },
            runs: runs.map { ContextPackBuilder.runningEntry($0.run) }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let json = (try? encoder.encode(shared)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        var lines = ["Overreach previewed your plan (overreach.plan) and it is not what I expected."]
        lines.append(trimmed.isEmpty ? "Please review it with me." : "What I want: \(trimmed)")
        if extendsPlan {
            lines.append("Your reply used \"mode\": \"extend\", so it was merged with my current plan.")
        }
        lines.append("Importing it would leave this plan (blocks that have not ended and runs from today on):")
        lines.append("```json\n\(json)\n```")
        if !removed.isEmpty {
            lines.append("It would remove:")
            lines += removed
        }
        lines.append("""
            Send the whole plan again as overreach.plan v2 with "mode": "replace": every block, with its \
            "weekAdjustments" (including "routineVariants"), "runSessions" and "strengthWindows", and every dated \
            run I should have from the first block's start, \
            including what I keep from above. Completed runs and runs I moved or postponed stay anyway.
            """)
        lines.append("The reply must validate against the overreach.plan v2 JSON Schema: \(PlanMessage.schemaURL)")
        return lines.joined(separator: "\n")
    }

    private struct RevisionPlan: Encodable {
        let blocks: [ContextPack.Block]
        let runs: [ContextPack.NextRun]
    }

    private static func summary(of block: TrainingBlock) -> String {
        let weeks = block.plannedWeeks.map { ", \($0) weeks" } ?? ""
        return "\"\(block.name ?? block.focus.rawValue)\" (\(block.focus.rawValue) from \(block.start)\(weeks))"
    }

    private static func summary(of run: PlannedRun) -> String {
        var parts = [run.day.description, run.purpose.rawValue]
        if let minutes = run.durationMinutes { parts.append("\(minutes) min") }
        if let meters = run.distanceMeters { parts.append("\(meters) m") }
        return parts.joined(separator: " ")
    }
}
