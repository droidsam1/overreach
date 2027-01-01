import Analytics
import Domain
import Foundation
import PresentationKit

/// The general phase texts of `cycle-guidance-content` (ADR-0079, spec S10): the only claims allowed. Education
/// from group studies, never built from the athlete's data, and no load, volume or rest changes with it.
enum CyclePhaseGuide {
    /// The phases that have a text, in cycle order.
    static let phases: [CyclePhase] = [.menstrual, .follicular, .ovulatory, .luteal, .lateLuteal]

    static func name(_ phase: CyclePhase) -> String? {
        switch phase {
        case .menstrual: L10n.text("Menstrual period")
        case .follicular: L10n.text("Before ovulation")
        case .ovulatory: L10n.text("Around ovulation")
        case .luteal: L10n.text("Early luteal")
        case .lateLuteal: L10n.text("Days before the period")
        case .unknown: nil
        }
    }

    static func description(_ phase: CyclePhase) -> CyclePhaseGuideModel.Entry? {
        let text: String
        switch phase {
        case .menstrual:
            // "Train by how you feel" is a coaching heuristic, not a tested rule.
            text = L10n.text(
                "Some people have cramps, tiredness or heavy legs; others notice nothing. Train by how you feel."
            )
        case .follicular:
            text = L10n.text("On average, strength and endurance differ little or not at all from other phases.")
        case .ovulatory:
            text = L10n.text("A date estimate cannot tell when ovulation happens. No training change is supported.")
        case .luteal:
            // "May feel warmer" is inferred from core temperature; no study here measured the sensation.
            text = L10n.text(
                "Temperature and breathing can be a bit higher. The same effort may feel warmer in the heat."
            )
        case .lateLuteal:
            text = L10n.text(
                "Some people notice bloating, mood changes or tiredness. Nothing says you will have a bad day."
            )
        case .unknown:
            return nil
        }
        return entry(text, guidance(.limited))
    }

    /// One note for every phase: no amount changes with the calendar.
    static var fuelling: CyclePhaseGuideModel.Entry {
        entry(
            L10n.text("Eat enough in every phase, with the same protein range all month."),
            CyclePracticalNotes.fuellingEvidence
        )
    }

    /// The same in every phase: what is known about each outcome across the cycle.
    static var outcomes: [CyclePhaseGuideModel.Outcome] {
        [
            outcome(
                .strength, L10n.text("Strength"),
                L10n.text("Average differences between phases are trivial and uncertain."), guidance(.limited)
            ),
            outcome(
                .effort, L10n.text("Effort"),
                L10n.text("Perceived effort in aerobic exercise shows no difference on average."), guidance(.limited)
            ),
            outcome(
                .running, L10n.text("Running"),
                L10n.text(
                    "Heart rate at the same pace can run slightly higher after ovulation; economy findings conflict."
                ),
                guidance(.limited)
            ),
            outcome(
                .recovery, L10n.text("Recovery"),
                L10n.text("Resting heart rate rises a little and HRV falls after ovulation for many people."),
                EvidenceReference(key: "cycle-phase-baselines", level: .moderate)
            ),
        ]
    }

    /// The references behind the texts, as listed in `docs/evidence.md`. Citations are not translated.
    static var sources: [CyclePhaseGuideModel.Source] {
        let symptoms = L10n.text("Symptoms")
        let strength = L10n.text("Strength")
        let effort = L10n.text("Effort")
        let running = L10n.text("Running")
        let temperature = L10n.text("Temperature and breathing")
        let recovery = L10n.text("Recovery")
        let listed = [
            source("Taim et al., Sports Medicine, 2023", symptoms, "10.1007/s40279-023-01871-8"),
            source("McNulty et al., Sports Medicine, 2020", strength, "10.1007/s40279-020-01319-3"),
            source(
                "Colenso-Semple et al., Frontiers in Sports and Active Living, 2023", strength,
                "10.3389/fspor.2023.1054542"
            ),
            link(
                "Prado et al., Journal of Women's Health Physical Therapy, 2024", effort,
                "https://pubmed.ncbi.nlm.nih.gov/38659609/"
            ),
            source(
                "Goldsmith and Glaister, Journal of Sports Medicine and Physical Fitness, 2020", running,
                "10.23736/S0022-4707.20.10229-9"
            ),
            source(
                "Barba-Moreno et al., Journal of Strength and Conditioning Research, 2022", running,
                "10.1519/JSC.0000000000003447"
            ),
            source(
                "Giersch et al., Journal of Science and Medicine in Sport, 2020", temperature,
                "10.1016/j.jsams.2020.05.014"
            ),
            source(
                "Rattley et al., Respiratory Physiology & Neurobiology, 2025", temperature,
                "10.1016/j.resp.2025.104468"
            ),
            source("Alzueta et al., International Journal of Women's Health, 2022", recovery, "10.2147/IJWH.S341917"),
            source("Schmalenberger et al., Journal of Clinical Medicine, 2019", recovery, "10.3390/jcm8111946"),
        ]
        return listed.compactMap { $0 }
    }

    private static func guidance(_ level: EvidenceLevel) -> EvidenceReference {
        EvidenceReference(key: "cycle-guidance-content", level: level)
    }

    private static func entry(_ text: String, _ reference: EvidenceReference) -> CyclePhaseGuideModel.Entry {
        CyclePhaseGuideModel.Entry(text: text, evidence: reference.level.displayName)
    }

    private static func outcome(
        _ id: CyclePhaseOutcome, _ name: String, _ text: String, _ reference: EvidenceReference
    ) -> CyclePhaseGuideModel.Outcome {
        CyclePhaseGuideModel.Outcome(id: id, name: name, entry: entry(text, reference))
    }

    private static func source(_ citation: String, _ topic: String, _ doi: String) -> CyclePhaseGuideModel.Source? {
        link(citation, topic, "https://doi.org/" + doi)
    }

    private static func link(_ citation: String, _ topic: String, _ address: String) -> CyclePhaseGuideModel.Source? {
        URL(string: address).map { CyclePhaseGuideModel.Source(citation: citation, topic: topic, url: $0) }
    }
}
