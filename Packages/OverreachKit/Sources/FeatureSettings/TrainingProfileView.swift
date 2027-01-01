import DesignSystem
import Domain
import SettingsPresentation
import SwiftUI

public struct TrainingProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: TrainingProfileModel
    private let onSave: () -> Void

    public init(model: TrainingProfileModel, onSave: @escaping () -> Void) {
        _model = State(initialValue: model)
        self.onSave = onSave
    }

    public var body: some View {
        Form {
            if let message = model.errorMessage {
                Section {
                    InlineNotice(
                        Text(message), tone: .critical,
                        retry: model.isLoaded ? nil : { Task { await model.load() } }
                    )
                }
            }
            if model.isLoaded {
                goalSection
                aboutSection
                walkingSection
                devicesSection
            } else if model.errorMessage == nil {
                ProgressView()
            }
        }
        .disabled(model.isSaving)
        .navigationTitle("Training profile")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .navigationBarBackButtonHidden(model.isSaving)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }
                    .disabled(!model.canSave)
            }
        }
        .task { await model.load() }
    }

    private var goalSection: some View {
        @Bindable var model = model
        return Section {
            Picker("Goal", selection: $model.goalKind) {
                if model.goalKind == nil {
                    Text("None").tag(TrainingGoal.Kind?.none)
                }
                ForEach(model.goalOptions) { option in
                    Text(option.name).tag(TrainingGoal.Kind?.some(option.value))
                }
            }
        } footer: {
            Text("Plan advice is judged against this goal. You can change it in Plan.")
        }
    }

    private var aboutSection: some View {
        @Bindable var model = model
        return Section {
            Picker("Sex", selection: $model.sex) {
                Text("Not provided").tag(BiologicalSex?.none)
                ForEach(model.sexOptions) { option in
                    Text(option.name).tag(BiologicalSex?.some(option.value))
                }
            }
            if model.showsCycleTracking {
                Picker("Birth year", selection: $model.birthYear) {
                    Text("Not provided").tag(Int?.none)
                    ForEach(model.birthYearOptions, id: \.self) { year in
                        Text(verbatim: String(year)).tag(Int?.some(year))
                    }
                }
                Picker("Cycle tracking", selection: $model.cycleTracking) {
                    ForEach(model.cycleOptions) { option in
                        Text(option.name).tag(option.value)
                    }
                }
            }
            if model.asksContraceptionStop {
                Toggle("I know when I stopped hormonal contraception", isOn: $model.knowsContraceptionStop)
                if model.knowsContraceptionStop {
                    DatePicker("If you stopped a hormonal method, when?", selection: $model.contraceptionStop,
                               in: model.stopDateRange, displayedComponents: .date)
                }
                Text(
                            "Use the last active pill, removal day or next injection due day. Skip future dates."
                        )
                        Text(
                            "Removal applies to patches, rings, implants and hormonal IUDs."
                        )
                    .font(.footnote)
            }
            if model.asksAboutLastPeriod {
                Picker("Was your last period more than 12 months ago?", selection: $model.noPeriodForAYear) {
                    Text("Not provided").tag(Bool?.none)
                    Text("Yes").tag(Bool?.some(true))
                    Text("No").tag(Bool?.some(false))
                }
            }
        } header: {
            Text("About you")
        } footer: {
            Text("Optional. It is only used as training context.")
        }
    }

    private var walkingSection: some View {
        @Bindable var model = model
        return Section {
            Toggle("I walk a dog", isOn: $model.walkingRoutine.hasDog)
            if model.walkingRoutine.hasDog {
                TextField("Dog's name", text: $model.dogName)
            }
            Picker("Usual walks per day", selection: $model.walkingRoutine.usualWalksPerDay) {
                Text("Not sure").tag(Int?.none)
                ForEach(model.walkOptions, id: \.self) { count in
                    Text(count.formatted()).tag(Int?.some(count))
                }
            }
            if model.showsWalkDetails {
                Toggle("These walks can't be skipped", isOn: $model.walkingRoutine.walksAreFixed)
                Toggle("I can jog during them", isOn: $model.walkingRoutine.canRunDuringWalks)
            }
        } header: {
            Text("Walking")
        } footer: {
            Text("Advice adapts to your walks and never removes the ones you can't skip.")
        }
    }

    private var devicesSection: some View {
        Section {
            device("Apple Watch", wearable: .appleWatch)
            device("Garmin", wearable: .garmin)
            device("Another watch or ring", wearable: .otherWatch)
        } header: {
            Text("Your devices")
        } footer: {
            Text("Pick all that apply. The app only shows what your devices measure.")
        }
    }

    private func device(_ title: LocalizedStringKey, wearable: Wearable) -> some View {
        Toggle(title, isOn: Binding(
            get: { model.isSelected(wearable) },
            set: { model.setWearable(wearable, isSelected: $0) }
        ))
    }

    private func save() {
        Task {
            if await model.save() {
                dismiss()
                onSave()
            }
        }
    }
}
