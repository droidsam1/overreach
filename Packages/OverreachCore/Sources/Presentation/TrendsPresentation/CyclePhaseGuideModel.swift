import Domain
import Foundation
import Observation
import PresentationKit

/// The outcomes of the This phase screen, in the order shown.
public enum CyclePhaseOutcome: Sendable { case strength, effort, running, recovery }

/// The This phase screen: a phase to read about, starting on the estimated one, and what is known per outcome.
@MainActor
@Observable
public final class CyclePhaseGuideModel {
    public struct Option: Identifiable, Equatable, Sendable {
        public let phase: CyclePhase
        public let name: String
        public var id: CyclePhase { phase }
    }

    public struct Entry: Equatable, Sendable {
        public let text: String
        public let evidence: String
    }

    public struct Outcome: Identifiable, Equatable, Sendable {
        public let id: CyclePhaseOutcome
        public let name: String
        public let entry: Entry
    }

    public struct Source: Identifiable, Equatable, Sendable {
        public let citation: String
        public let topic: String
        public let url: URL
        public var id: URL { url }
    }

    /// The phase being read; `nil` until one is picked when none is estimated.
    public var selection: CyclePhase?

    /// Today's estimate. Never around ovulation: a date estimate cannot place it.
    private let estimated: CyclePhase?

    /// Why today's estimate is only a rough one.
    private let caveats: [String]
    private let isFromLHTest: Bool

    init(estimated: CyclePhase?, caveats: [String] = [], isFromLHTest: Bool = false) {
        self.caveats = caveats
        self.isFromLHTest = isFromLHTest
        let estimate = estimated == .ovulatory || estimated == .unknown ? nil : estimated
        self.estimated = estimate
        selection = estimate
    }

    public var options: [Option] {
        CyclePhaseGuide.phases.compactMap { phase in
            CyclePhaseGuide.name(phase).map { Option(phase: phase, name: $0) }
        }
    }

    public var description: Entry? { selection.flatMap { CyclePhaseGuide.description($0) } }

    /// Says which phase is today's estimate, only while it is the one being read.
    public var estimateNote: String? {
        guard selection != nil, selection == estimated else { return nil }
        return isFromLHTest
            ? L10n.text("Today's estimated phase, from your logged LH test.")
            : L10n.text("Today's estimated phase, counted from your period dates.")
    }

    /// Shown with the note, as on the Cycle card.
    public var estimateCaveats: [String] { estimateNote == nil ? [] : caveats }

    public var outcomes: [Outcome] { CyclePhaseGuide.outcomes }
    /// The same in every phase (`cycle-luteal-nutrition`).
    public var fuelling: Entry { CyclePhaseGuide.fuelling }
    public var sources: [Source] { CyclePhaseGuide.sources }
    public var disclaimer: String { HealthAdviceText.disclaimer }
}

extension CycleModel {
    /// `nil` outside a natural cycle and while care is needed now: the texts speak of ovulation and of training.
    public func phaseGuideModel() -> CyclePhaseGuideModel? {
        guard case .ready(let screen) = state, screen.showsPhaseGuide else { return nil }
        return CyclePhaseGuideModel(
            estimated: screen.phase?.phase, caveats: screen.phase?.caveats ?? [],
            isFromLHTest: screen.phase?.isFromLHTest ?? false
        )
    }
}
