import DesignSystem
import PresentationKit
import SwiftUI
import TodayPresentation

/// The daily check-in: sick, energy, soreness and a note. Renders `CheckInModel`; `onSaved` reloads Today.
struct CheckInView: View {
    @Bindable var model: CheckInModel
    let onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss

    /// A menu picker over optional answers; the dash is "not answered".
    private func optionalPicker<Value: Hashable & Sendable>(
        _ title: String, selection: Binding<Value?>, options: [Option<Value>]
    ) -> some View {
        Picker(title, selection: selection) {
            Text(verbatim: "–").tag(Value?.none)
            ForEach(options) { option in
                Text(option.name).tag(Optional(option.value))
            }
        }
    }

    @ViewBuilder private var painQuestions: some View {
        optionalPicker(model.painZoneTitle, selection: $model.pain.zone, options: model.painZoneOptions)
        optionalPicker(model.painSideTitle, selection: $model.pain.side, options: model.painSideOptions)
        optionalPicker(model.painExtentTitle, selection: $model.pain.extent, options: model.painExtentOptions)
        optionalPicker(model.painQualityTitle, selection: $model.pain.quality, options: model.painQualityOptions)
        if model.asksPainFollowUp {
            optionalPicker(
                model.painSeverityTitle, selection: $model.pain.severityDuringActivity,
                options: model.painSeverityOptions
            )
            optionalPicker(
                model.painSettledTitle, selection: $model.pain.settledOvernight, options: model.painYesNoOptions
            )
            optionalPicker(
                model.painStiffnessTitle, selection: $model.pain.morningStiffness, options: model.painYesNoOptions
            )
            optionalPicker(
                model.painLimitsTitle, selection: $model.pain.limitsMovement, options: model.painYesNoOptions
            )
            optionalPicker(
                model.painWorseTitle, selection: $model.pain.worseThanYesterday, options: model.painYesNoOptions
            )
            optionalPicker(model.painOnsetTitle, selection: $model.pain.onset, options: model.painOnsetOptions)
        }
    }

    private var redFlags: some View {
        Section(model.redFlagsTitle) {
            ForEach(model.redFlagOptions) { option in
                Toggle(
                    option.name,
                    isOn: Binding(
                        get: { model.isRedFlagOn(option.value) },
                        set: { model.setRedFlag(option.value, isOn: $0) }
                    )
                )
            }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if let question = model.contextQuestionTitle {
                    Section {
                        Picker(selection: $model.contextAnswer) {
                            ForEach(model.contextOptions) { option in
                                Text(option.name).tag(Optional(option.value))
                            }
                        } label: {
                            Text(question)
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } header: {
                        Text(question)
                    }
                }

                if let question = model.deviationQuestionTitle {
                    Section {
                        Picker(selection: $model.deviationCause) {
                            ForEach(model.deviationOptions) { option in
                                Text(option.name).tag(Optional(option.value))
                            }
                        } label: {
                            Text(question)
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } header: {
                        Text(question)
                    }
                }

                Section {
                    Toggle("I'm sick", isOn: $model.isSick)
                    Toggle(
                        "Chest discomfort, unusual breathlessness or dizziness", isOn: $model.hasExerciseWarningSigns
                    )
                } footer: {
                    Text("Mark sick if you have a fever or feel ill today.")
                }

                if let question = model.legResponseQuestionTitle {
                    Section {
                        Picker(selection: $model.legResponse) {
                            ForEach(model.legResponseOptions) { option in
                                Text(option.name).tag(Optional(option.value))
                            }
                        } label: {
                            Text(question)
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } header: {
                        Text(question)
                    }
                }

                Section("Energy") {
                    Picker("Energy", selection: $model.energy) {
                        ForEach(model.energyOptions) { option in
                            Text(option.name).tag(Optional(option.value))
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section("Muscle soreness") {
                    Picker("Muscle soreness", selection: $model.soreness) {
                        ForEach(model.sorenessOptions) { option in
                            Text(option.name).tag(Optional(option.value))
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section(CheckInModel.stressTitle) {
                    Picker(CheckInModel.stressTitle, selection: $model.stress) {
                        ForEach(model.stressOptions) { option in
                            Text(option.name).tag(Optional(option.value))
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section(CheckInModel.sleepQualityTitle) {
                    Picker(CheckInModel.sleepQualityTitle, selection: $model.sleepQuality) {
                        ForEach(model.sleepQualityOptions) { option in
                            Text(option.name).tag(Optional(option.value))
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section {
                    Toggle(model.painToggleTitle, isOn: $model.reportsLocalizedPain)
                    if model.reportsLocalizedPain { painQuestions }
                }
                if model.reportsLocalizedPain { redFlags }

                Section("Note") {
                    TextField("Anything worth remembering", text: $model.note, axis: .vertical)
                        .lineLimit(1...4)
                }

                if let error = model.errorMessage {
                    Section {
                        InlineNotice(Text(error), tone: .critical)
                    }
                }
            }
            .navigationTitle("Check-in")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            if await model.save() {
                                onSaved()
                                dismiss()
                            }
                        }
                    }
                    .disabled(!model.canSave)
                }
            }
        }
    }
}
