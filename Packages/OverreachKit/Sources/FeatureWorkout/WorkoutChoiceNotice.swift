import DesignSystem
import Domain
import SwiftUI
import WorkoutPresentation

struct WorkoutChoiceNotice: View {
    let model: WorkoutModel

    var body: some View {
        if let message = model.effortSaveError {
            InlineNotice(Text(verbatim: message), tone: .critical,
                         retry: { Task { await model.retryEffortSave() } })
        }
    }
}

struct WorkoutLoggingGuide: View {
    let model: WorkoutModel

    var body: some View {
        VStack {
            WorkoutChoiceNotice(model: model)
            SetLoggingGuide(showsRepsInReserve: Binding(
                get: { model.showsRepsInReserve },
                set: { value in Task { await model.setEffortScale(value ? .repsInReserve : .rpe) } }
            ))
        }
    }
}
