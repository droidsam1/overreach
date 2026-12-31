import DesignSystem
import Domain
import PresentationKit
import SwiftUI
import WorkoutPresentation

struct ExerciseSubstitutionView: View {
    let model: WorkoutModel
    let original: DraftExercise
    let applied: () -> Void
    @State private var query = ""
    @State private var focus: TrainingFocus?
    @State private var feasible = false
    @State private var preview: SubstitutionPreview?
    @State private var load = ""
    @State private var difficulty = ""
    @State private var reps = 8
    @State private var rpe = 7.0
    @State private var isLoading = false
    @State private var failed = false
    @State private var causesPain = false
    @State private var painRestricted: Set<UUID> = []

    init(model: WorkoutModel, original: DraftExercise, applied: @escaping () -> Void) {
        self.model = model
        self.original = original
        self.applied = applied
        _focus = State(initialValue: model.priorityStrengthLifts.contains(original.exercise.id)
            ? .strength : (original.isFocusInferred ? nil : original.focus))
    }

    var body: some View {
        Form {
            Section {
                Text(original.exercise.displayName).font(.headline)
                Text(verbatim: original.exercise.substitutionSummary).font(.subheadline)
                Text(verbatim: model.targetSummary(for: original).targetLine)
                Picker("Confirm today's purpose", selection: $focus) {
                    Text("Unconfirmed purpose").tag(TrainingFocus?.none)
                    ForEach(TrainingFocus.allCases, id: \.self) { value in
                        Text(verbatim: value.displayName).tag(Optional(value))
                    }
                }
                .disabled(model.priorityStrengthLifts.contains(original.exercise.id))
                Toggle("Suitable equipment and difficulty available", isOn: $feasible)
            }
            if let preview {
                previewSection(preview)
            } else {
                choices
            }
        }
        .navigationTitle(Text("Change exercise"))
        .searchable(text: $query)
        .disabled(isLoading)
        .keyboardDoneButton()
        .onChange(of: focus) { _, _ in preview = nil }
        .onChange(of: feasible) { _, _ in preview = nil }
    }

    private var choices: some View {
        ForEach(SubstitutionTier.allCases, id: \.rawValue) { tier in
            let rows = model.substitutionChoices(
                for: original, query: query, focus: focus, feasible: feasible, restricted: painRestricted
            ).inTier(tier)
            if !rows.isEmpty {
                Section {
                    ForEach(rows) { choice in
                        Button {
                            isLoading = true
                            Task {
                                preview = await model.substitutionPreview(
                                    for: original.id, substitute: choice.exercise, focus: focus, feasible: feasible
                                )
                                load = preview?.startingLoad(unit: model.weightUnit) ?? ""
                                difficulty = ""
                                causesPain = false
                                reps = preview?.startingReps ?? 8
                                rpe = preview?.startingRPE ?? 7
                                isLoading = false
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(choice.exercise.displayName)
                                Text(verbatim: choice.explanation).font(.subheadline)
                                Text(verbatim: choice.details).font(.caption)
                            }
                            .multilineTextAlignment(.leading)
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Text(verbatim: tier.title)
                }
            }
        }
    }

    private func previewSection(_ preview: SubstitutionPreview) -> some View {
        let edited = preview.edited(load: load, unit: model.weightUnit, reps: reps, rpe: rpe)
        return Section {
            Text(preview.replacement.exercise.displayName).font(.headline)
            Text(verbatim: edited.explanation)
            Text(verbatim: preview.basis)
            Text(verbatim: model.targetSummary(for: edited.replacement).targetLine)
            if !preview.replacement.usesDuration {
                Stepper(value: $reps, in: 1...30) {
                    Text(verbatim: L10n.format("Reps: {1}", reps))
                }
                Stepper(value: $rpe, in: 5...max(5, preview.maximumRPE ?? 9), step: 0.5) {
                    Text(verbatim: L10n.format("Target RPE: {1}", rpe))
                }
            }
            if let seconds = preview.replacement.workingSets.first?.durationSeconds {
                Text(verbatim: L10n.format("Duration: {1} seconds", seconds))
            }
            if preview.replacement.exercise.equipment == .bodyweight {
                Text("Choose assistance or difficulty before adding weight. Keep the setup consistent.")
                TextField("Difficulty or assistance", text: $difficulty, axis: .vertical)
            } else {
                TextField("Available load", text: $load).numericKeyboard(decimal: true)
                Text(verbatim: model.weightUnit.symbol)
            }
            Toggle("This exercise causes pain", isOn: $causesPain)
                .onChange(of: causesPain) { _, restricted in
                    let id = preview.replacement.exercise.id
                    if restricted { painRestricted.insert(id) } else { painRestricted.remove(id) }
                }
            Text("Review the changed target. Only this workout changes; logged sets stay on the original exercise.")
            Text(verbatim: HealthAdviceText.disclaimer)
                .font(.footnote)
            if failed { Text("Could not apply the change. Return and try again.") }
            Button("Confirm exercise change") {
                if model.applySubstitution(edited, load: load, difficulty: difficulty) {
                    applied()
                } else {
                    failed = true
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(causesPain || !preview.canApply(load: load, difficulty: difficulty, unit: model.weightUnit))
            Button("Choose another exercise") { self.preview = nil }
        }
    }
}
