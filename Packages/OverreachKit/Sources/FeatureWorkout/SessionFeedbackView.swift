import DesignSystem
import PresentationKit
import SwiftUI
import WorkoutPresentation

/// Renders `SessionFeedbackModel` in the session report.
struct SessionFeedbackView: View {
    @State private var model: SessionFeedbackModel

    init(model: SessionFeedbackModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        SessionFeedbackSection(
            content: SessionFeedbackContent(
                title: model.title, question: model.question, scaleHint: model.scaleHint, choices: model.choices,
                selected: model.selected, savedText: model.savedText, notesTitle: model.notesTitle,
                saveNotesTitle: model.saveNotesTitle, canSaveNotes: model.canSaveNotes,
                checkInTitle: model.checkInTitle, errorMessage: model.errorMessage, isReady: model.isReady
            ),
            notes: Bindable(model).notes,
            select: { value in Task { await model.select(value) } },
            saveNotes: { Task { await model.saveNotes() } }
        )
        .task { await model.load() }
        // A typed note is not lost when the report closes without "Save note".
        .onDisappear { Task { await model.saveNotes() } }
    }
}

extension WorkoutModel {
    func feedbackSection(_ report: SessionReport) -> AnyView {
        AnyView(SessionFeedbackView(model: makeFeedbackModel(for: report)))
    }
}
