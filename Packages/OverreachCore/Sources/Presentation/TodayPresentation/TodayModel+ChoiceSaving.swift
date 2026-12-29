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

    public func retryChoiceSave() async {
        await retryChoice?()
    }
}
