import DesignSystem
import Domain
import PlanPresentation
import SwiftUI

struct RunningCalendarEntryView: View {
    let model: PlanModel
    @State var draft: RunningCalendarDraft
    @Environment(\.dismiss) private var dismiss
    @State private var choices: [RunningCompletionChoice] = []
    @State private var confirmRemoval = false

    init(model: PlanModel, draft: RunningCalendarDraft) {
        self.model = model
        _draft = State(initialValue: draft)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let message = model.errorMessage {
                    InlineNotice(Text(message), tone: .critical)
                }
                Section {
                    DatePicker("Date", selection: $draft.date, displayedComponents: .date)
                        .disabled(draft.completion != nil)
                    Picker("Session type", selection: $draft.purpose) {
                        ForEach(model.runningSessionOptions) { option in Text(option.name).tag(option.value) }
                    }
                    if draft.showsWorkoutDetails {
                        TextField("Planned minutes (0 if unknown)", value: $draft.minutes, format: .number)
                        TextField("Planned distance in km (0 if unknown)", value: $draft.distanceKm, format: .number)
                    }
                }
                if let notice = model.sessionCeilingNotice(for: draft) {
                    Section {
                        Card(tone: .caution) {
                            VStack(alignment: .leading, spacing: Spacing.small) {
                                InlineNotice(Text(notice.explanation.text), tone: .caution)
                                Text(notice.explanation.evidence).font(.caption).foregroundStyle(.secondary)
                                Button(notice.shortenTitle) { draft = notice.shortened }
                            }
                        }
                    }
                }
                if draft.showsWorkoutDetails {
                    prescriptionSection
                }
                if draft.showsCompletion && !choices.isEmpty {
                    Section {
                        Picker("Recorded run", selection: $draft.completion) {
                            Text("Unlinked").tag(nil as PlannedRunCompletion?)
                            ForEach(choices) { choice in Text(choice.title).tag(Optional(choice.completion)) }
                        }
                    } footer: {
                        Text("To move a completed entry, unlink the recorded run first.")
                    }
                }
                if draft.canConfirmRoadMarathon {
                    Section {
                        Toggle("Confirm this as a completed road marathon", isOn: $draft.confirmedRoadMarathon)
                    } footer: {
                        Text("Confirm only a road race you completed. Trail races and ordinary runs do not qualify.")
                    }
                }
                if !draft.isNew && !draft.isSuggestedRunMove {
                    Button("Remove running day", role: .destructive) { confirmRemoval = true }
                        .disabled(model.isSavingProfile)
                }
            }
            .disabled(draft.isSuggestedRunMove)
            .navigationTitle("Running day")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { if await model.saveRunningEntry(draft) { dismiss() } } }
                        .disabled(!draft.canSave || model.isSavingProfile)
                }
            }
            .confirmationDialog("Remove this planned day?", isPresented: $confirmRemoval, titleVisibility: .visible) {
                Button("Remove running day", role: .destructive) {
                    Task { if await model.removeRunningEntry(draft.id) { dismiss() } }
                }
            }
            .onChange(of: draft.date) { draft.postponed = false }
            .onChange(of: draft.purpose) { _, purpose in
                if purpose != .race { draft.confirmedRoadMarathon = false }
            }
            .onChange(of: draft.completion) { _, _ in
                draft.confirmedRoadMarathon = false
            }
            .task(id: draft.date) {
                choices = []
                guard !draft.isSuggestedRunMove else { return }
                let available = await model.runningCompletionChoices(for: draft)
                if !Task.isCancelled { choices = available }
            }
        }
    }

    private var prescriptionSection: some View {
        Section("Run details") {
            TextField("Repetitions (0 if none)", value: $draft.repetitions, format: .number)
            if draft.repetitions > 0 {
                TextField("Recovery seconds (0 if none)", value: $draft.recoverySeconds, format: .number)
            }
            Picker("Intensity basis", selection: $draft.intensityBasis) {
                Text("None").tag(nil as PlannedRun.IntensityBasis?)
                ForEach(model.runningIntensityOptions) { option in Text(option.name).tag(Optional(option.value)) }
            }
            if let label = draft.intensityTargetLabel {
                TextField(label, value: $draft.intensityTarget, format: .number)
            }
            if draft.showsRacePriority {
                Picker("Race priority", selection: $draft.racePriority) {
                    Text("None").tag(nil as PlannedRun.RacePriority?)
                    ForEach(model.racePriorityOptions) { option in Text(option.name).tag(Optional(option.value)) }
                }
            }
            if draft.showsPostpone {
                Toggle("Postpone this run", isOn: $draft.postponed)
            }
        }
    }
}
