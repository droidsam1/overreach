import Domain

extension ProspectiveCounts {
    var report: String {
        var lines = [
            "## Prospective coaching outcomes",
            "",
            "- Decisions outside the eligible window or without a matching recorded next-set exposure: \(excluded)",
            "- Withdrawn next-set exposures: \(withdrawn)",
            "- Unmatched or ineligible follow-ups: \(unmatchedFollowUps)",
            "- Observation stopped early: \(stopped ? "yes" : "no")",
            "",
            "| Policy | Sport | Exposure | Weeks | Offers | Applied offers | Accepted | Declined |"
                + " Overridden | Unobserved | Ignored | Unknown |"
                + " Unknown policy | Strength reps pairs | Strength RPE pairs | Running pairs | Recovery pairs |"
                + " Follow-up unavailable |",
            "| " + Array(repeating: "---", count: 18).joined(separator: " | ") + " |",
        ]
        let policies = Set(groups.keys.compactMap(\.policy)).sorted {
            if $0.family != $1.family { return $0.family < $1.family }
            return $0.revision < $1.revision
        }
        let ordered = groups.sorted {
            order($0.key, policies: policies).lexicographicallyPrecedes(order($1.key, policies: policies))
        }
        var changes: [String] = []
        var missing: [String] = []
        for (group, tally) in ordered {
            let policy = label(group.policy, policies: policies)
            let weeks = group.window == 1 ? "1-2" : "3-4"
            let parts = [group.exposure.rawValue, group.mode, group.direction]
            let exposure = parts.compactMap { $0 }.joined(separator: " ")
            let prefix = [policy, group.sport.rawValue, exposure, weeks]
            var values = prefix
            values.append(String(tally.responses.values.reduce(0, +)))
            values.append(String(tally.appliedOffers))
            for response in ProspectiveInput.Response.allCases {
                values.append(String(tally.responses[response, default: 0]))
            }
            values.append(String(tally.unknownPolicy))
            for measure in ProspectiveInput.Measure.allCases {
                values.append(String(tally.matched[measure, default: 0]))
            }
            values.append(String(tally.unavailable))
            lines.append(row(values))
            for measure in ProspectiveInput.Measure.allCases {
                if let missingCount = tally.missingMeasures[measure] {
                    missing.append(row(prefix + [measure.rawValue, String(missingCount)]))
                }
            }
            for measure in ProspectiveInput.Measure.allCases where tally.matched[measure, default: 0] > 0 {
                var change = prefix
                change.append(measure.rawValue)
                let directions = tally.changes[measure] ?? [:]
                for direction in ProspectiveInput.Change.allCases {
                    change.append(String(directions[direction, default: 0]))
                }
                change.append(String(tally.missingMeasures[measure, default: 0]))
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
        if !missing.isEmpty {
            lines += ["", "### Missing prespecified measures", "",
                      "| Policy | Sport | Exposure | Weeks | Measure | Missing |",
                      "| --- | --- | --- | --- | --- | --- |"]
            lines += missing
        }
        let work = groups.filter { $0.key.exposure == .nextSet }
        if !work.isEmpty {
            lines += ["", "### Linked next-set work", "",
                      "| Policy | Mode | Direction | Weeks | Linked | Overrides | Missing | Applied | Followed |",
                      "| --- | --- | --- | --- | --- | --- | --- | --- | --- |",
]
            var effortRows: [String] = []
            for (group, tally) in work.sorted(by: { order($0.key, policies: policies)
                .lexicographicallyPrecedes(order($1.key, policies: policies)) }) {
                let prefix = [label(group.policy, policies: policies), group.mode ?? "unknown",
                              group.direction ?? "unknown", group.window == 1 ? "1-2" : "3-4"]
                let linked = [String(tally.linkedWork), String(tally.overrides), String(tally.missingWork),
                              String(tally.appliedSets), "\(tally.followed)/\(tally.appliedSets)"]
                let effort = ["\(tally.withinBand)/\(tally.rated)", "\(tally.exhausted)/\(tally.rated)",
                              "\(tally.missedReps)/\(tally.withReps)",
                              "\(tally.followed - tally.rated)/\(tally.followed)"]
                lines.append(row(prefix + linked))
                effortRows.append(row(prefix + effort))
            }
            lines += ["",
                      "| Policy | Mode | Direction | Weeks | Effort band | RPE 10 | Missed reps | Missing ratings |",
                      "| --- | --- | --- | --- | --- | --- | --- | --- |"] + effortRows
        }
        let firstAdverse = adverseRecorded ? String(adverseByWindow[1, default: 0]) : "unavailable"
        let secondAdverse = adverseRecorded ? String(adverseByWindow[2, default: 0]) : "unavailable"
        let stopTiming = stopWindow.map(String.init) ?? "unavailable"
        lines += ["", "### Observation monitoring", "", "Stop reason: \(stopReason)",
                  "Stop window: \(stopTiming)",
                  "Adverse reports in weeks 1-2: \(firstAdverse)",
                  "Adverse reports in weeks 3-4: \(secondAdverse)",
                  "Recorded preference changes: \(preferenceChanges)",
                  "Strata with both modes: \(routineOffers.values.filter { $0.count == 2 }.count)",
                  "Routines without both modes have no mode comparison."]
        if !routineOffers.isEmpty {
            lines += ["", "### Routine mode comparisons", "",
                      "| Stratum | Policy | Direction | Weeks | Manual offers | Automatic offers | Comparison |",
                      "| --- | --- | --- | --- | --- | --- | --- |"]
            let strata = routineOffers.keys.sorted { stratumLabel($0) < stratumLabel($1) }
            for (index, stratum) in strata.enumerated() {
                let offers = routineOffers[stratum] ?? [:]
                let manual = offers[false, default: 0]
                let automatic = offers[true, default: 0]
                lines.append(row([String(index + 1), label(stratum.policy, policies: policies), stratum.direction,
                                  stratum.window == 1 ? "1-2" : "3-4", String(manual), String(automatic),
                                  manual > 0 && automatic > 0 ? "available" : "unavailable"]))
                let order = (recordedOrders[stratum] ?? []).joined(separator: ", ")
                lines.append("- Exposure order for row \(index + 1): \(order)")
            }
            lines += routineOutcomeRows(strata)
        }
        if hasPlan {
            lines += ["", "### Plan adherence", "",
                      "| Weeks | Original completed | Original planned | Revised completed | Revised planned |",
                      "| --- | --- | --- | --- | --- |"]
            for window in 1...2 {
                lines.append(row([window == 1 ? "1-2" : "3-4",
                    String(planCompleted[window, default: 0]), String(planOriginal[window, default: 0]),
                    String(planRevisedCompleted[window, default: 0]), String(planRevised[window, default: 0])]))
            }
            for change in ["cancelled", "added", "rescheduled"] {
                lines.append("- \(change): \(planChanges[change, default: 0])")
            }
        } else {
            lines += ["", "Plan adherence unavailable."]
        }
        if groups.isEmpty { lines += ["", "No eligible decisions are recorded."] }
        lines += [
            "",
            "Change directions describe the locally recorded measure. Missing follow-ups remain unavailable.",
            "These observations do not establish coaching effects or injury prevention.",
        ]
        return lines.joined(separator: "\n")
    }

    private func stratumLabel(_ value: Stratum) -> String {
        [value.routine.uuidString, value.policy.family, String(value.policy.revision),
         value.direction, value.definition, String(value.window)].joined(separator: "|")
    }

    private func routineOutcomeRows(_ strata: [Stratum]) -> [String] {
        var rows = ["", "### Routine outcomes", "",
                    "| Routine | Weeks | Mode | Measure | Higher | Same | Lower | Missing |",
                    "| --- | --- | --- | --- | --- | --- | --- | --- |"]
        for (index, stratum) in strata.enumerated() {
            for mode in [false, true] {
                guard let tally = routineTallies[stratum]?[mode] else { continue }
                for measure in ProspectiveInput.Measure.allCases {
                    guard let missing = tally.missingMeasures[measure] else { continue }
                    let changes = tally.changes[measure] ?? [:]
                    rows.append(row([String(index + 1), stratum.window == 1 ? "1-2" : "3-4",
                                     mode ? "automatic" : "manual", measure.rawValue,
                                     String(changes[.higher, default: 0]), String(changes[.same, default: 0]),
                                     String(changes[.lower, default: 0]), String(missing)]))
                }
            }
        }
        return rows
    }

    private func label(_ policy: PolicyRevision?, policies: [PolicyRevision]) -> String {
        guard let policy, let index = policies.firstIndex(of: policy) else { return "unknown" }
        return "policy \(index + 1) r\(policy.revision)"
    }

    private func order(_ group: Group, policies: [PolicyRevision]) -> [Int] {
        let policy = group.policy.flatMap { policies.firstIndex(of: $0) } ?? -1
        let sport = TrainingDiscipline.strength == group.sport ? 0 : 1
        let exposure = ProspectiveInput.Exposure.allCases.firstIndex(of: group.exposure) ?? 0
        let mode = PilotCounts.Mode.allCases.firstIndex {
            String(describing: $0) == group.mode
        } ?? -1
        let direction = group.direction == "increase" ? 0 : (group.direction == "reduction" ? 1 : -1)
        return [policy, sport, exposure, group.window, mode, direction]
    }

    private func row(_ values: [String]) -> String {
        "| " + values.joined(separator: " | ") + " |"
    }
}
