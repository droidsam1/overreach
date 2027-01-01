import DesignSystem
import SwiftUI
import WorkoutPresentation

/// An exercise reduced to its name and size, so any exercise can be dragged anywhere without scrolling past sets.
/// VoiceOver moves it with actions, as the exercise menu does.
struct ExerciseOrderCard: View {
    let model: WorkoutModel
    let exercise: DraftExercise

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text(exercise.name).font(.headline)
                Text(exercise.collapsedSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Move up") { model.moveExercise(exercise.id, by: -1) }
        .accessibilityAction(named: "Move down") { model.moveExercise(exercise.id, by: 1) }
    }
}

struct ProgressionPicker: View {
    let model: WorkoutModel
    let exerciseID: DraftExercise.ID
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let offer = model.progressionOffer(for: exerciseID) {
                    Text(offer.lastSession).font(.subheadline.monospacedDigit())
                    if let note = offer.note {
                        Text(note).font(.footnote).foregroundStyle(.secondary)
                    }
                    Section {
                        ForEach(offer.options) { option in
                            Button {
                                Task {
                                    if await model.chooseProgression(option, for: exerciseID) { dismiss() }
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                                    Text(option.title).font(.headline)
                                    Text(option.detail).font(.subheadline).foregroundStyle(.secondary)
                                    Text(option.preview).font(.subheadline.monospacedDigit()).foregroundStyle(.primary)
                                }
                                .padding(.vertical, Spacing.xSmall)
                            }
                        }
                    } footer: {
                        Text("Choosing an option updates today's sets and saves the method for this exercise.")
                    }
                    .disabled(model.isSavingProgression)
                }
                if model.isSavingProgression {
                    ProgressView("Saving progression…")
                }
                if let message = model.progressionSaveError {
                    InlineNotice(Text(message), tone: .critical)
                }
            }
            .navigationTitle("Choose progression")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .inlineTitle(true)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }.disabled(model.isSavingProgression)
                }
            }
        }
        .interactiveDismissDisabled(model.isSavingProgression)
    }
}
