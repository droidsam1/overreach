import PlanPresentation
import PresentationKit
import SwiftUI

struct VolumeTrialReviewView: View {
    @State var model: VolumeTrialReviewModel
    let nextTrial: VolumeTrialModel?

    var body: some View {
        @Bindable var model = model
        Form {
            if let reading = model.reading {
                Section("Trial follow-up") {
                    Text(model.exerciseName ?? L10n.text("Exercise unavailable"))
                    Text(L10n.format("Planned sets {1} · Completed sets {2}",
                                     String(reading.window.plannedSets), String(reading.completedSets)))
                    Text(L10n.format("Original plan sets {1}", String(reading.window.originalSets)))
                    if reading.missedWeeks > 0 {
                        Text(L10n.format("Weeks without a logged exercise {1}", String(reading.missedWeeks)))
                    }
                }
                Section("Comparison windows") {
                    Text(L10n.format("Baseline {1} – {2}", date(reading.window.baseline),
                                     date(reading.window.start.addingTimeInterval(-1))))
                    Text(L10n.format("Trial {1} – {2}", date(reading.window.start),
                                     date(reading.window.end.addingTimeInterval(-1))))
                }
                Section("Compare the anchor lift") {
                    Toggle("Both windows have complete workout logs", isOn: $model.confirmsCoverage)
                    Toggle("Equipment and technique stayed the same", isOn: $model.confirmsContext)
                    Picker("Reference load and effort", selection: $model.reference) {
                        Text("Select a reference").tag(nil as VolumeTrialReviewModel.Reference?)
                        ForEach(model.references) { reference in
                            Text(L10n.format("{1} kg · RPE {2}", reference.load.formatted(),
                                             reference.effort.formatted())).tag(Optional(reference))
                        }
                    }
                    switch reading.result {
                    case .improved: Text("Matched reps improved")
                    case .worse: Text("Matched reps decreased")
                    case .indeterminate: Text("Result is indeterminate")
                    }
                    if case let .compared(before, after) = reading.comparison,
                       let first = before.medianReps, let second = after.medianReps {
                        Text(L10n.format("Median reps {1} → {2}", first.formatted(), second.formatted()))
                    }
                    Text("This comparison cannot establish why performance changed or whether muscle size changed.")
                        .font(.footnote)
                }
                Section("Recovery and running context") {
                    contextRow("Average sleep hours {1} → {2}", first: model.baselineSleep, second: model.trialSleep)
                    contextRow("Recorded running km {1} → {2}", first: model.baselineKm, second: model.trialKm)
                    if model.contextPartial {
                        Text("Some context sources could not be read or matched completely.")
                    }
                    if model.runningIncreased {
                        Text("Running distance also increased during the trial.")
                    }
                }
                Section {
                    Text("The original plan resumes after the trial. A new change requires a new preview.")
                    if let nextTrial {
                        NavigationLink("Preview another change") { VolumeTrialView(model: nextTrial) }
                    }
                }
            } else if model.failed {
                Text("Could not read the current plan. Try again.")
                Button("Try again") { Task { await model.load() } }
            } else if model.loading {
                ProgressView()
            } else {
                Text("This trial is no longer available for review.")
            }
        }
        .navigationTitle("Review volume trial")
        .task { await model.load() }
    }

    private func date(_ value: Date) -> String {
        value.formatted(date: .abbreviated, time: .omitted)
    }

    private func contextRow(_ key: String, first: Double?, second: Double?) -> some View {
        Text(L10n.format(key, first?.formatted() ?? L10n.text("Unavailable"),
                         second?.formatted() ?? L10n.text("Unavailable")))
    }
}
