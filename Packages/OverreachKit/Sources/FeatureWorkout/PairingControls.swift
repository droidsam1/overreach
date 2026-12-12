import Domain
import PresentationKit
import SwiftUI
import WorkoutPresentation

/// Optional advanced controls shared by routine drafts and the active workout.
struct PairingControls: View {
    let choices: [PairChoice]
    let rows: [PairRow]
    let onPair: (PairChoice, Bool) -> Void
    let onUpdate: (ExercisePair) -> Void
    let onUnpair: (UUID) -> Void
    @State private var accessoriesConfirmed = false
    @State private var equipmentConfirmed = false

    var body: some View {
        DisclosureGroup("Paired sets") {
            Text(PairingText.guidance)
            Text(PairingText.rest).font(.footnote)
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 12) {
                    Text(row.title).font(.headline)
                    Text(row.estimate).font(.footnote)
                    restEditor(row.pair, "Transition rest (seconds)", \.transitionSeconds)
                    restEditor(row.pair, "Between rounds (seconds)", \.roundSeconds)
                    restEditor(row.pair, "First exercise recovery (seconds)", \.firstRecoverySeconds)
                    restEditor(row.pair, "Second exercise recovery (seconds)", \.secondRecoverySeconds)
                    Button("Unpair — equipment unavailable") { onUnpair(row.id) }
                        .frame(minHeight: 44)
                }
            }
            if !choices.isEmpty {
                Toggle("These are accessories, with no heavy, power or priority work", isOn: $accessoriesConfirmed)
                Toggle("Both pieces of equipment are available", isOn: $equipmentConfirmed)
                ForEach(choices) { choice in
                    Button {
                        onPair(choice, accessoriesConfirmed && equipmentConfirmed)
                    } label: {
                        Text(L10n.format("Pair {1}", choice.title))
                            .frame(minHeight: 44)
                    }
                    .disabled(!accessoriesConfirmed || !equipmentConfirmed)
                }
            } else {
                Text("Pairing needs adjacent non-competing accessories with known muscle mappings.")
                    .font(.footnote)
            }
            Text(PairingText.fallback).font(.footnote)
            Text(PairingText.effort).font(.footnote)
            Text(HealthAdviceText.disclaimer).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func restEditor(
        _ pair: ExercisePair, _ label: LocalizedStringKey, _ keyPath: WritableKeyPath<ExercisePair, Int>
    ) -> some View {
        Stepper(
            value: Binding(
                get: { pair[keyPath: keyPath] },
                set: { seconds in
                    var edited = pair
                    edited[keyPath: keyPath] = seconds
                    onUpdate(edited)
                }
            ), in: 0...3_600, step: 15
        ) {
            VStack(alignment: .leading) {
                Text(label)
                Text(pair[keyPath: keyPath], format: .number).monospacedDigit()
            }
        }
    }
}
