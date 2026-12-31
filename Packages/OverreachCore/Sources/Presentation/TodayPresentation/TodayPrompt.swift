/// The one secondary prompt Today shows under the hero (ADR-0041, rule 2).
public enum TodayPrompt: Int, CaseIterable, Comparable, Sendable {
    case rotationOffer, sourceFailure, confirmBreak, runPain, runEffort, dogRun, periodFlow, checkIn,
         deloadFollowUp,
         weekReplan, postMarathonReturn, runOffer, connectHealth,
         connectGarmin, dogWalk, profileQuestion

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    /// What is true on Today right now; the priority rule only reads this.
    struct Facts: Equatable {
        var rotationOffer = false
        var sourceFailure = false
        var confirmBreak = false
        var runPain = false
        var runEffort = false
        var dogRun = false
        var periodFlow = false
        var checkIn = false
        var deloadFollowUp = false
        var weekReplan = false
        var postMarathonReturn = false
        var runOffer = false
        var connectHealth = false
        var connectGarmin = false
        var dogWalk = false
        var profileQuestion = false
        /// The prompt the primary action already shows, which is never repeated.
        var shownByPrimary: TodayPrompt?
    }

    /// The strength rotation offer adjusts the hero's own session, so it comes first. A break confirmation takes
    /// precedence over the recent run question, which expires in two days, and a pain report over the rest. A source
    /// failure waits while a run question is pending (#1089), and so does a break confirmation then, because it
    /// would rest on a partial history. The check-in can change the week proposal, which takes precedence over the
    /// soft run offer.
    /// The remaining prompts follow in case order (ADR-0041).
    static func next(_ facts: Facts) -> TodayPrompt? {
        let failureWaits = facts.sourceFailure && (facts.runPain || facts.runEffort)
        let applicable: [TodayPrompt: Bool] = [
            .rotationOffer: facts.rotationOffer, .sourceFailure: facts.sourceFailure && !failureWaits,
            .confirmBreak: facts.confirmBreak && !failureWaits, .runPain: facts.runPain, .runEffort: facts.runEffort,
            .dogRun: facts.dogRun, .periodFlow: facts.periodFlow,
            .checkIn: facts.checkIn, .weekReplan: facts.weekReplan,
            .postMarathonReturn: facts.postMarathonReturn, .runOffer: facts.runOffer,
            .deloadFollowUp: facts.deloadFollowUp,
            .connectHealth: facts.connectHealth, .connectGarmin: facts.connectGarmin, .dogWalk: facts.dogWalk,
            .profileQuestion: facts.profileQuestion
        ]
        return allCases.first { applicable[$0] == true && $0 != facts.shownByPrimary }
    }
}
