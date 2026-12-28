import Analytics
import Domain
import Foundation
import PresentationKit

/// The one-tap feeling scale of the pending check-in prompt. The values are the check-in's energy scale
/// (`CheckInModel.energyOptions`), so a tap stores exactly what the full sheet would.
@MainActor
enum QuickCheckIn {

    static var options: [ScaleOption] { CheckInModel.symbolEnergyScale }

    /// Answers at or below the readiness rules' low-energy line change the decision, so the full check-in opens
    /// next (sleep, stress, pain can say why).
    static func needsDetails(_ answer: Int, settings: ReadinessRules.Settings) -> Bool {
        answer <= settings.lowEnergy
    }
}

extension TodayModel {
    /// "More: sleep, stress, pain…" opens the full check-in; its title sits next to the quick options.
    public var quickCheckInMoreTitle: String { L10n.text("More: sleep, stress, pain…") }

    func quickCheckInOptions() -> [ScaleOption] { QuickCheckIn.options }

    /// Saves the answer over today's check-in (every other field stays), then reloads so the verdict can change.
    func saveQuickCheckIn(_ answer: Int, now: Date) async -> Bool {
        guard let sheet = makeCheckInModel(now: now), QuickCheckIn.options.contains(where: { $0.value == answer })
        else { return false }
        sheet.energy = answer
        let saved = await sheet.save()
        // An unchanged answer has nothing to save; a failed save keeps the prompt as it was.
        guard saved || !sheet.canSave else { return false }
        await reloadAfterCheckInSaved(now: now)
        return saved
    }

    /// Reloads after a saved check-in. When the check-in held the prompt slot, or the slot was already handled, the
    /// next prompt waits for the next load, as after the other answers (ADR-0041).
    public func reloadAfterCheckInSaved(now: Date = .now) async {
        // A workout in progress hides the rotation offer, which can leave the check-in in the slot.
        let keepsSlotQuiet = promptHandledLoad == activeLoadCount
            || pendingPrompt == .checkIn || pendingPrompt(continuing: .reviewDraft) == .checkIn
        await load(now: now)
        if keepsSlotQuiet { dismissPendingPrompt() }
    }
}
