import Foundation
import PresentationKit

extension TodayModel {
    func choiceSaved() {
        choiceSaveError = nil
        retryChoice = nil
    }

    func choiceFailed(retry: @escaping @MainActor () async -> Void) {
        choiceSaveError = L10n.text("Could not save your choice. Try again.")
        retryChoice = retry
    }

    func choiceChanged(now: Date) {
        choiceSaveError = L10n.text("The plan changed. Reload the preview before confirming.")
        retryChoice = { [weak self] in
            guard let self else { return }
            await load(now: now)
            choiceSaved()
        }
    }

    public func retryChoiceSave() async {
        await retryChoice?()
    }
}
