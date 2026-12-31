import Analytics

enum WeekReplanNotes {
    static func effortNotes(_ proposal: WeekReplanner.Proposal) -> [String] {
        proposal.effortReviews.flatMap { item -> [String] in
            var notes: [String] = []
            if item.raceWeek {
                if let gap = item.daysSinceRun {
                    notes.append(L10n.format("{1} days since the last recorded run.", gap))
                } else {
                    notes.append(L10n.text("Recent running history is unavailable."))
                }
                if let minutes = item.comparableMinutes {
                    notes.append(L10n.format("Comparable hard run: {1} min.", minutes))
                } else {
                    notes.append(L10n.text(
                        "Comparable effort is unknown. Review an easier option or leave the session out."
                    ))
                }
            }
            if let replaced = item.replacedMinutes {
                let proposed = item.needsEasierReview ? min(30, item.proposedMinutes ?? 30) : item.proposedMinutes
                if let proposed {
                    notes.append(L10n.format(
                        "Replacing {1} min with {2} min ({3} min difference).", replaced, proposed, proposed - replaced
                    ))
                }
            }
            return notes
        }
    }

    static func disclaimer(_ proposal: WeekReplanner.Proposal) -> String? {
        let healthContext = proposal.triggers.contains { trigger in
            switch trigger {
            case .lowReadiness, .illnessEnded: true
            case .missedRun, .missedStrength: false
            }
        }
        return proposal.effortReviews.contains { $0.raceWeek } || healthContext ? HealthAdviceText.disclaimer : nil
    }
}
