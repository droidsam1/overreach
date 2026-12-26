/// Markdown rendering of the counts, ready to paste into the pilot issue.
extension PilotCounts {
    private typealias Row = (labels: [String], tally: Tally)

    var report: String {
        var lines = [
            "## Next-set pilot",
            "",
            "- Saved workouts read: \(savedWorkouts)",
            "- Recorded workouts: \(recordedWorkouts)/\(savedWorkouts)",
            "- Started with automatic adjustment on: \(startedAutomatic)/\(recordedWorkouts)",
            "- Started with automatic adjustment off: \(recordedWorkouts - startedAutomatic)/\(recordedWorkouts)",
            "- Workouts with a newer, unsupported log: \(unsupportedLogs)/\(savedWorkouts)",
            "- Records of another kind, left out: \(otherKindRecords)",
            "- Withdrawn sets, left out below: \(withdrawnSets)",
        ]
        let changes = rows(advice: false)
        if changes.isEmpty {
            lines += ["", "No suggestions with a new target are recorded."]
        } else {
            lines += section(
                "Suggestions with a new target",
                headers: ["Policy", "Mode", "Change", "Exposures", "Applied", "Changed", "Dismissed", "Ignored",
                          "Unknown action"],
                rows: changes.map { row in
                    row.labels + ["\(row.tally.exposures)"] + Action.allCases.map {
                        "\(row.tally.actions[$0, default: 0])/\(row.tally.exposures)"
                    }
                }
            )
            lines += section(
                "Sets where the change was applied",
                headers: ["Policy", "Mode", "Change", "Overridden", "Followed", "In effort band", "RPE 10",
                          "Missed reps", "Missing rating"],
                rows: changes.map { row in
                    let tally = row.tally
                    return row.labels + [
                        "\(tally.overridden)/\(tally.appliedSets)", "\(tally.followed)/\(tally.appliedSets)",
                        "\(tally.withinBand)/\(tally.rated)", "\(tally.exhausted)/\(tally.rated)",
                        "\(tally.missedReps)/\(tally.withReps)", "\(tally.missingRating)/\(tally.followed)",
                    ]
                }
            )
        }
        let advice = rows(advice: true)
        if !advice.isEmpty {
            lines += section(
                "Advice without a new target",
                headers: ["Policy", "Mode", "Exposures"],
                rows: advice.map { $0.labels + ["\($0.tally.exposures)"] }
            )
        }
        lines += [
            "",
            "Counts from one athlete's saved workouts. They do not show that a suggestion caused an outcome.",
        ]
        return lines.joined(separator: "\n")
    }

    /// One row per recorded group, then the pooled rows.
    private func rows(advice: Bool) -> [Row] {
        let selected = groups.filter { ($0.key.direction == nil) == advice }
        guard !selected.isEmpty else { return [] }
        let ordered = selected.sorted { Self.order($0.key).lexicographicallyPrecedes(Self.order($1.key)) }
        var rows: [Row] = ordered.map { group, tally in
            var labels = [Self.label(group.policy), "\(group.mode)"]
            if let direction = group.direction { labels.append("\(direction)") }
            return (labels, tally)
        }
        let pooled = ["pooled: all policies", "pooled: all modes"]
        if advice {
            rows.append((pooled, selected.values.reduce(Tally(), +)))
        } else {
            for direction in Direction.allCases {
                let tallies = selected.filter { $0.key.direction == direction }.values
                rows.append((pooled + ["\(direction)"], tallies.reduce(Tally(), +)))
            }
            rows.append((pooled + ["pooled: both"], selected.values.reduce(Tally(), +)))
        }
        return rows
    }

    private func section(_ title: String, headers: [String], rows: [[String]]) -> [String] {
        let table = [headers, headers.map { _ in "---" }] + rows
        return ["", "### \(title)", ""] + table.map { "| " + $0.joined(separator: " | ") + " |" }
    }

    private static func label(_ policy: Policy) -> String {
        guard let revision = policy.revision else { return "unknown" }
        return policy.isKnownFamily ? "next-set r\(revision)" : "other family r\(revision)"
    }

    /// Known revisions first, then other families, then unknown.
    private static func order(_ group: Group) -> [Int] {
        let family = group.policy.revision == nil ? 2 : (group.policy.isKnownFamily ? 0 : 1)
        return [family, group.policy.revision ?? 0, group.mode.rawValue, group.direction?.rawValue ?? 0]
    }
}
