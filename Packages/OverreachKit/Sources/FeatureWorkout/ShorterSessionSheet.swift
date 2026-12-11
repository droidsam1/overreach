import DesignSystem
import SwiftUI
import WorkoutPresentation

/// Priorities are explicitly selected here, never inferred from recovery or the time budget.
struct ShorterSessionSheet: View {
    @State private var model: ShorterSessionModel

    init(model: WorkoutModel) {
        _model = State(initialValue: ShorterSessionModel(workout: model))
    }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let preview = model.preview
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $model.minutes, in: 5...180, step: 5) {
                        Text("Remaining time: \(model.minutes) min")
                    }
                    ForEach(model.exercises) { exercise in
                        Toggle(isOn: Binding(
                            get: { model.protected.contains(exercise.id) },
                            set: { selected in
                                model.protect(exercise.id, selected: selected)
                            }
                        )) {
                            Text(exercise.name)
                        }
                    }
                    Toggle("Allow omission of non-priority work", isOn: $model.allowOmission)
                } header: {
                    Text("Protect these exercises")
                } footer: {
                    Text("Completed sets, warm-ups and manually edited sets stay in this workout.")
                }
                Section("Preview") {
                    Text(preview.time).font(.headline)
                    Text(preview.message)
                    ForEach(preview.rows) { row in
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            Text(row.name).font(.headline)
                            Text(row.sets)
                            Text(row.time).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Text(preview.uncertainty).font(.footnote)
                    Button("Apply shorter session") {
                        if model.apply() { dismiss() }
                    }
                    .disabled(!preview.canApply)
                    .buttonStyle(PrimaryButtonStyle(activity: .strength))
                }
                Section("Why this suggestion?") {
                    Text(preview.reason)
                    Text(preview.disclaimer).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Shorten this session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Keep session", role: .cancel) { dismiss() }
                }
            }
        }
    }
}
