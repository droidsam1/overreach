import DesignSystem
import PresentationKit
import SwiftUI
import WorkoutPresentation

struct RoutinePreviewSheet: View {
    let preview: RoutinePreview
    let model: WorkoutModel

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(preview.reason)
                    if preview.isLightChoice {
                        Text(L10n.text(
                            "Today’s example is informational. Review these targets before starting."
                        ))
                        .font(.footnote).foregroundStyle(.secondary)
                        Text(HealthAdviceText.disclaimer).font(.footnote).foregroundStyle(.secondary)
                    }
                    if let guidance = preview.guidance {
                        Text(guidance).foregroundStyle(.secondary)
                        Text(HealthAdviceText.disclaimer).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section {
                    rows(preview.adapted)
                    pairRows(preview.adaptedPairs)
                    if let notice = preview.pairingNotice { Text(notice).font(.footnote) }
                } header: {
                    Text(preview.isLightChoice ? L10n.text("Light option") : L10n.text("Adapted workout"))
                }
                Section {
                    if preview.isLightChoice {
                        Text("Original routine").font(.headline)
                        rows(preview.original)
                        pairRows(preview.originalPairs)
                    } else {
                        DisclosureGroup("Original routine") {
                            rows(preview.original)
                            pairRows(preview.originalPairs)
                        }
                    }
                }
                Section {
                    let title = preview.isLightChoice
                        ? L10n.text("Start light workout") : L10n.text("Start adapted workout")
                    Button(title) {
                        model.startPreviewedRoutine(adapted: true)
                    }
                        .buttonStyle(PrimaryButtonStyle(activity: .strength))
                    Button("Start original routine") { model.startPreviewedRoutine(adapted: false) }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
            .navigationTitle(preview.name)
            .inlineTitle(true)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { model.cancelRoutinePreview() }
                }
            }
        }
    }

    private func pairRows(_ rows: [PairRow]) -> some View {
        ForEach(rows) { row in
            VStack(alignment: .leading) {
                Text(row.title).font(.headline)
                Text(row.estimate).font(.footnote)
                Text(PairingText.rest).font(.footnote)
            }
        }
    }

    private func rows(_ rows: [RoutinePreview.ExerciseRow]) -> some View {
        ForEach(rows) { row in
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text(row.name).font(.headline)
                ForEach(Array(row.sets.enumerated()), id: \.offset) { _, target in
                    Text(target).foregroundStyle(.secondary)
                }
                if let explanation = row.explanation {
                    Text(explanation).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}
