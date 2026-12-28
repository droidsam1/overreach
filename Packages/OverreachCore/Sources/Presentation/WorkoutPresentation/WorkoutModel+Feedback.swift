import PresentationKit

extension WorkoutModel {
    /// The questions shown with the report of a finished session.
    public func makeFeedbackModel(for report: SessionReport) -> SessionFeedbackModel {
        SessionFeedbackModel(
            sessionID: report.id, startedAt: report.startedAt, workouts: workouts, backup: backup, clock: clock
        )
    }
}
