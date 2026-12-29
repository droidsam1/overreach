import PresentationKit

extension HistoryModel {
    /// The questions shown with a reopened report. A save also refreshes the listed session, so a later edit starts
    /// from it.
    public func makeFeedbackModel(for report: SessionReport) -> SessionFeedbackModel {
        SessionFeedbackModel(
            sessionID: report.id, startedAt: report.startedAt, workouts: workouts, backup: backup,
            onSaved: { [weak self] in self?.didSave($0) }
        )
    }
}
