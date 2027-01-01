import Domain

extension ProspectiveCounts {
    var report: String {
        var lines = [
            "## Prospective coaching outcomes",
            "",
            "- Decisions outside the eligible window or without a matching recorded next-set exposure: \(excluded)",
            "- Unmatched or ineligible follow-ups: \(unmatchedFollowUps)",
            "- Observation stopped early: \(stopped ? "yes" : "no")",
            "",
            "| Policy | Sport | Exposure | Weeks | Offers | Accepted | Declined | Overridden | Response unknown |"
                + " Unknown policy | Strength pairs | Running pairs | Recovery pairs | Follow-up unavailable |",
            "| " + Array(repeating: "---", count: 14).joined(separator: " | ") + " |",
        ]
        let policies = Set(groups.keys.compactMap(\.policy)).sorted {
            if $0.family != $1.family { return $0.family < $1.family }
            return $0.revision < $1.revision
        }
        let ordered = groups.sorted {
            order($0.key, policies: policies).lexicographicallyPrecedes(order($1.key, policies: policies))
        }
        var changes: [String] = []
        for (group, tally) in ordered {
            let policy = label(group.policy, policies: policies)
            let weeks = group.window == 1 ? "1-2" : "3-4"
            let prefix = [policy, group.sport.rawValue, group.exposure.rawValue, weeks]
            var values = prefix
            values.append(String(tally.responses.values.reduce(0, +)))
            for response in ProspectiveInput.Response.allCases {
                values.append(String(tally.responses[response, default: 0]))
            }
            values.append(String(tally.unknownPolicy))
            for measure in ProspectiveInput.Measure.allCases {
                values.append(String(tally.matched[measure, default: 0]))
            }
            values.append(String(tally.unavailable))
            lines.append(row(values))
            for measure in ProspectiveInput.Measure.allCases where tally.matched[measure, default: 0] > 0 {
                var change = prefix
                change.append(measure.rawValue)
                let directions = tally.changes[measure] ?? [:]
                for direction in ProspectiveInput.Change.allCases {
                    change.append(String(directions[direction, default: 0]))
                }
                change.append(String(tally.missingChange[measure, default: 0]))
                changes.append(row(change))
            }
        }
        if !changes.isEmpty {
            lines += [
                "", "### Recorded changes", "",
                "| Policy | Sport | Exposure | Weeks | Measure | Higher | Same | Lower | Unavailable |",
                "| --- | --- | --- | --- | --- | --- | --- | --- | --- |",
            ]
            lines += changes
        }
        if groups.isEmpty { lines += ["", "No eligible decisions are recorded."] }
        lines += [
            "",
            "Change directions describe the locally recorded measure. Missing follow-ups remain unavailable.",
            "These observations do not establish coaching effects or injury prevention.",
        ]
        return lines.joined(separator: "\n")
    }

    private func label(_ policy: PolicyRevision?, policies: [PolicyRevision]) -> String {
        guard let policy, let index = policies.firstIndex(of: policy) else { return "unknown" }
        return "policy \(index + 1) r\(policy.revision)"
    }

    private func order(_ group: Group, policies: [PolicyRevision]) -> [Int] {
        let policy = group.policy.flatMap { policies.firstIndex(of: $0) } ?? -1
        let sport = TrainingDiscipline.strength == group.sport ? 0 : 1
        let exposure = ProspectiveInput.Exposure.allCases.firstIndex(of: group.exposure) ?? 0
        return [policy, sport, exposure, group.window]
    }

    private func row(_ values: [String]) -> String {
        "| " + values.joined(separator: " | ") + " |"
    }
}
