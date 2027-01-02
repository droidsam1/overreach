import Foundation

/// A confirmed, temporary change to one routine's exercise in future block weeks.
public struct VolumeTrial: Hashable, Codable, Sendable {
    public struct Entry: Hashable, Codable, Sendable {
        public let week: Int
        public let variant: TrainingBlock.RoutineVariant

        public init(week: Int, variant: TrainingBlock.RoutineVariant) {
            self.week = week
            self.variant = variant
        }
    }

    public let blockStart: CalendarDay
    public let entries: [Entry]

    public init(blockStart: CalendarDay, entries: [Entry]) {
        self.blockStart = blockStart
        self.entries = entries
    }

    public func isActive(on day: CalendarDay, calendar: Calendar) -> Bool {
        entries.contains {
            (1...52).contains($0.week)
                && blockStart.adding(days: ($0.week - 1) * 7 + 6, calendar: calendar) >= day
        }
    }

    /// A removed or edited variant no longer belongs to this trial.
    public func installed(in blocks: [TrainingBlock], on day: CalendarDay, calendar: Calendar) -> Bool {
        guard let block = blocks.first(where: { $0.start == blockStart && $0.isDeclared }) else { return false }
        return entries.contains { entry in
            (1...52).contains(entry.week)
                && blockStart.adding(days: (entry.week - 1) * 7 + 6, calendar: calendar) >= day
                && Self.contains(entry, in: block)
        }
    }

    public func matches(in blocks: [TrainingBlock]) -> Bool {
        guard let block = blocks.first(where: { $0.start == blockStart && $0.isDeclared }),
              !entries.isEmpty else { return false }
        return entries.allSatisfy { entry in
            Self.contains(entry, in: block)
        }
    }

    private static func contains(_ entry: Entry, in block: TrainingBlock) -> Bool {
        block.weekAdjustments.contains {
            $0.week == entry.week && $0.routineVariants?.contains(entry.variant) == true
        }
    }

    /// Remove only the exact variants we installed. Leave subsequent edits and other week settings intact.
    public func undo(in blocks: inout [TrainingBlock], today: CalendarDay, calendar: Calendar) {
        guard blocks.filter({ $0.start == blockStart && $0.isDeclared }).count == 1,
              let blockIndex = blocks.firstIndex(where: { $0.start == blockStart && $0.isDeclared }) else { return }
        for entry in entries where (1...52).contains(entry.week) {
            let start = blockStart.adding(days: (entry.week - 1) * 7, calendar: calendar)
            guard start.adding(days: 6, calendar: calendar) >= today,
                  let index = blocks[blockIndex].weekAdjustments.firstIndex(where: { $0.week == entry.week }),
                  var variants = blocks[blockIndex].weekAdjustments[index].routineVariants,
                  let variantIndex = variants.firstIndex(of: entry.variant) else { continue }
            variants.remove(at: variantIndex)
            blocks[blockIndex].weekAdjustments[index].routineVariants = variants.isEmpty ? nil : variants
            let adjustment = blocks[blockIndex].weekAdjustments[index]
            if adjustment.routineVariants == nil && adjustment.setsMultiplier == nil
                && adjustment.rpeOffset == nil && adjustment.runDoseMultiplier == nil {
                blocks[blockIndex].weekAdjustments.remove(at: index)
            }
        }
    }
}
