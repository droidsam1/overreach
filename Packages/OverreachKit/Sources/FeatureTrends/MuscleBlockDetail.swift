import DesignSystem
import Domain
import PresentationKit
import SwiftUI
import TrendsPresentation

struct MuscleBlockDetail: View {
    let model: RecoveryProgressModel
    let lift: StrengthPerformanceOption
    @State private var muscle: MuscleGroup?
    @State private var referenceID: String?
    @State private var first: Date
    @State private var second: Date
    @State private var coverage = false
    @State private var context = false
    @State private var firstRun = ""
    @State private var secondRun = ""

    init(model: RecoveryProgressModel, lift: StrengthPerformanceOption) {
        self.model = model
        self.lift = lift
        let dates = model.muscleBlockDefaultDates
        _first = State(initialValue: dates.first)
        _second = State(initialValue: dates.second)
    }

    var body: some View {
        let muscles = lift.muscleBlockMuscles
        let references = model.muscleBlockReferences(for: lift)
        let selectedMuscle = muscles.first { $0 == muscle } ?? muscles.first
        let reference = references.first { $0.id == referenceID } ?? references.first
        DisclosureGroup("Compare muscle blocks") {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Compare two completed two-week blocks using the same lift, load and effort.")
                    .font(.subheadline).foregroundStyle(.secondary)
                if let selectedMuscle, let reference {
                    LabeledContent("Reference lift", value: lift.title)
                    Picker("Muscle", selection: Binding(
                        get: { selectedMuscle }, set: { muscle = $0; resetConfirmation() }
                    )) {
                        ForEach(muscles, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    .frame(minHeight: 44)
                    Picker("Reference load and effort", selection: Binding(
                        get: { reference.id }, set: { referenceID = $0; resetConfirmation() }
                    )) {
                        ForEach(references) { Text($0.title).tag($0.id) }
                    }
                    .frame(minHeight: 44)
                    Text("Each block starts on the first day of the selected week and lasts two weeks.")
                        .font(.footnote).foregroundStyle(.secondary)
                    DatePicker("First block week", selection: $first, displayedComponents: .date)
                    DatePicker("Second block week", selection: $second, displayedComponents: .date)
                    Text("Recorded running distances may be incomplete. Enter totals to override them.")
                        .font(.footnote).foregroundStyle(.secondary)
                    TextField("First block running distance in km (optional)", text: $firstRun)
                        .overreachDecimalPad()
                    TextField("Second block running distance in km (optional)", text: $secondRun)
                        .overreachDecimalPad()
                    Toggle("Workout logs are complete for both blocks", isOn: $coverage)
                    Toggle("Same equipment, technique and muscle mapping in both blocks", isOn: $context)
                    if !validDistance(firstRun) || !validDistance(secondRun) {
                        Text("Enter a valid number using your locale's decimal separator.")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else if coverage && context {
                        let request = MuscleBlockRequest(
                            anchor: lift.exerciseID, muscle: selectedMuscle, reference: reference,
                            first: first, second: second, confirmsCoverage: coverage, confirmsContext: context,
                            firstRunningKm: model.muscleBlockRunningDistance(firstRun),
                            secondRunningKm: model.muscleBlockRunningDistance(secondRun)
                        )
                        reading(model.muscleBlockComparison(request))
                    } else if coverage && !context {
                        Text("A changed muscle mapping prevents comparison.")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        Text("Confirm coverage and matching conditions to compare.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } else {
                    Text("A mapped lift with recorded load and effort is needed.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Text(
                    "Set credit shows exposure. These observations cannot establish muscle gain or causality."
                )
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.top, Spacing.small)
        }
        .onChange(of: first) { resetConfirmation() }
        .onChange(of: second) { resetConfirmation() }
    }

    private func validDistance(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || model.muscleBlockRunningDistance(text) != nil
    }

    private func resetConfirmation() {
        coverage = false
        context = false
    }

    @ViewBuilder private func reading(_ value: MuscleBlockReading) -> some View {
        switch value {
        case let .compared(first, second, observation):
            blockRow(first)
            blockRow(second)
            Text(observation).font(.subheadline)
        case .unavailable:
            if let text = value.unavailableText {
                Text(text).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func blockRow(_ row: MuscleBlockRow) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            Text(row.period).font(.headline)
            Text(row.dose)
            Text(row.performance)
            Text(row.running)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}
