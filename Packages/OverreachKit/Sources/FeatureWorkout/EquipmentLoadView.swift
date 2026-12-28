import DesignSystem
import PresentationKit
import SwiftUI
import WorkoutPresentation

struct EquipmentLoadView: View {
    let model: WorkoutModel
    let exercise: DraftExercise
    @Environment(\.dismiss) private var dismiss
    @State private var availableLoad = ""
    @State private var increment = ""
    @State private var differentEquipment = false
    @State private var isEditingIncrement = false
    @State private var isSaving = false
    @State private var saveFailed = false

    var body: some View {
        Form {
            if isEditingIncrement {
                incrementSection
            } else {
                availableLoadSection
                Section {
                    NavigationLink {
                        ExerciseSubstitutionView(model: model, original: exercise, applied: { dismiss() })
                    } label: {
                        Label("Change exercise", systemImage: "arrow.triangle.swap")
                    }
                    .accessibilityIdentifier("workout.change.exercise")
                    Button("Edit load increment", systemImage: "slider.horizontal.3") {
                        increment = model.equipmentLoadText(for: exercise.id)
                        isEditingIncrement = true
                    }
                    .accessibilityIdentifier("workout.edit.increment")
                }
            }
        }
        .navigationTitle(isEditingIncrement ? Text("Edit load increment") : Text("Load unavailable"))
        #if os(iOS)
        .navigationBarBackButtonHidden(isSaving)
        #endif
        .keyboardDoneButton()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel) { dismiss() }
                    .disabled(isSaving)
            }
            if isEditingIncrement {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: saveIncrement)
                        .disabled(isSaving || !model.canSaveLoadIncrement(increment, for: exercise.id))
                }
            }
        }
    }

    private var availableLoadSection: some View {
        Section {
            HStack {
                TextField("Available load", text: $availableLoad)
                    .numericKeyboard(decimal: true)
                Text(verbatim: model.weightUnit.symbol).foregroundStyle(.secondary)
            }
            if let preview = model.equipmentPreview(
                for: exercise.id, load: availableLoad, differentEquipment: differentEquipment
            ) {
                Text(verbatim: preview.sets)
                    .monospacedDigit()
                if preview.changesDemand {
                    Text("This load may be easier or harder than the original target.")
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Enter a valid available load, zero or greater.")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }
            if differentEquipment {
                Text("We'll log these sets and leave them out of your weight progression.")
                Text("Start conservatively at the intended effort. Adjust the weight and reps after your first set.")
                Button("Undo") { differentEquipment = false }
            } else if exercise.canUseNonComparableWeight {
                Button("Weight isn't comparable") { differentEquipment = true }
            }
            Button("Apply to this workout") {
                model.useAvailableLoad(
                    availableLoad, for: exercise.id, differentEquipment: differentEquipment
                )
                dismiss()
            }
            .disabled(model.equipmentPreview(
                for: exercise.id, load: availableLoad, differentEquipment: differentEquipment
            ) == nil)
        } header: {
            Text(exercise.exercise.displayName)
        } footer: {
            Text("Enter a load the equipment offers, using your current weight unit.")
                .font(.subheadline)
                .foregroundStyle(.primary)
        }
    }

    private var incrementSection: some View {
        Section {
            HStack {
                TextField("Load increment", text: $increment)
                    .numericKeyboard(decimal: true)
                Text(verbatim: model.weightUnit.symbol).foregroundStyle(.secondary)
            }
            if saveFailed {
                Text("Could not save the load increment. Try again.")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text(exercise.exercise.displayName)
        } footer: {
            Text("The smallest jump you can make with this exercise.")
                .font(.subheadline)
                .foregroundStyle(.primary)
        }
    }

    private func saveIncrement() {
        isSaving = true
        saveFailed = false
        Task {
            let saved = await model.saveLoadIncrement(increment, for: exercise.id)
            isSaving = false
            if saved {
                dismiss()
            } else {
                saveFailed = true
            }
        }
    }
}
