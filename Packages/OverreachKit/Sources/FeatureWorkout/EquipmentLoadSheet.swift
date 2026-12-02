import DesignSystem
import PresentationKit
import SwiftUI
import WorkoutPresentation

struct EquipmentLoadSheet: View {
    let model: WorkoutModel
    let exercise: DraftExercise
    @Environment(\.dismiss) private var dismiss
    @State private var availableLoad = ""
    @State private var increment = ""
    @State private var differentEquipment = false
    @State private var isSaving = false
    @State private var saveFailed = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("Available load", text: $availableLoad)
                            .numericKeyboard(decimal: true)
                        Text(verbatim: model.weightUnit.symbol).foregroundStyle(.secondary)
                    }
                    Toggle("Different equipment", isOn: $differentEquipment)
                    if let preview = model.equipmentPreview(for: exercise.id, load: availableLoad) {
                        Text(verbatim: preview.sets)
                            .monospacedDigit()
                        if preview.changesDemand {
                            Text("This load may be easier or harder than the original target.")
                                .foregroundStyle(.secondary)
                        }
                        Button("Use for this workout") {
                            model.useAvailableLoad(
                                availableLoad, for: exercise.id, differentEquipment: differentEquipment
                            )
                            dismiss()
                        }
                    }
                } header: {
                    Text(exercise.exercise.displayName)
                } footer: {
                    Text("Enter a load the equipment offers, using your current weight unit.")
                }
                Section {
                    NavigationLink {
                        incrementEditor
                    } label: {
                        Label("Edit load increment", systemImage: "slider.horizontal.3")
                    }
                    .accessibilityIdentifier("workout.edit.increment")
                }
            }
            .navigationTitle("Load unavailable")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
            }
        }
        .keyboardDoneButton()
        .interactiveDismissDisabled(isSaving)
    }

    private var incrementEditor: some View {
        Form {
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
            } footer: {
                Text("The smallest jump you can make with this exercise.")
            }
        }
        .navigationTitle("Edit load increment")
        .onAppear { increment = model.equipmentLoadText(for: exercise.id) }
        #if os(iOS)
        .navigationBarBackButtonHidden(isSaving)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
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
                .disabled(isSaving || !model.canSaveLoadIncrement(increment, for: exercise.id))
            }
        }
    }
}
