import DesignSystem
import Domain
import HistoryPresentation
import PresentationKit
import SwiftUI

/// Sheet to correct a past session. Reuses the logger's set fields (`SetValueFields`).
/// Views only (ADR-0014): validation, options and edits live in `SessionEditorModel`.
struct SessionEditorView: View {
    @State private var model: SessionEditorModel
    let onSaved: (StrengthSession) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var isAddingExercise = false
    @State private var replacing: ReplaceTarget?
    @State private var isConfirmingDiscard = false

    init(model: SessionEditorModel, onSaved: @escaping (StrengthSession) -> Void) {
        _model = State(initialValue: model)
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            Form {
                SessionFields(model: model)
                if !model.issueMessages.isEmpty || model.errorMessage != nil {
                    Section {
                        if let message = model.errorMessage {
                            InlineNotice(Text(message), tone: .critical)
                        }
                        ForEach(model.issueMessages, id: \.self) { message in
                            InlineNotice(Text(message), tone: .caution)
                        }
                    }
                }
                ForEach($model.draft.entries) { $entry in
                    EntrySection(
                        model: model,
                        entry: $entry,
                        onReplace: { replacing = ReplaceTarget(id: entry.id) }
                    )
                }
                Section {
                    Button("Add exercise", systemImage: "plus.circle.fill") { isAddingExercise = true }
                } footer: {
                    Text("Empty sets and exercises without sets are removed when you save.")
                }
            }
            .navigationTitle("Edit session")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { toolbar }
            .keyboardDoneButton()
            .interactiveDismissDisabled(model.hasChanges)
            .sheet(isPresented: $isAddingExercise) {
                ExercisePicker(items: pickerItems) { model.addExercise(id: $0) }
            }
            .sheet(item: $replacing) { target in
                ExercisePicker(title: "Replace exercise", items: pickerItems) { id in
                    model.replaceExercise(of: target.id, withID: id)
                }
            }
            .confirmationDialog("Discard your changes?", isPresented: $isConfirmingDiscard) {
                Button("Discard changes", role: .destructive) { dismiss() }
            }
        }
    }

    private var pickerItems: [PickerItem] {
        model.exerciseChoices.map { PickerItem(id: $0.id, title: $0.name, searchTerms: $0.searchTerms) }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") {
                if model.hasChanges { isConfirmingDiscard = true } else { dismiss() }
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Save") {
                Task {
                    if let saved = await model.save() {
                        onSaved(saved)
                        dismiss()
                    }
                }
            }
            .disabled(!model.canSave)
        }
    }
}

/// The exercise entry whose exercise is being replaced.
private struct ReplaceTarget: Identifiable {
    let id: ExerciseEntry.ID
}

/// Name, times, focus and notes.
private struct SessionFields: View {
    @Bindable var model: SessionEditorModel

    var body: some View {
        Section("Session") {
            TextField("Name", text: $model.draft.name)
            DatePicker(
                "Start",
                selection: Binding(get: { model.draft.startedAt }, set: { model.moveStart(to: $0) })
            )
            if let endedAt = model.draft.endedAt {
                DatePicker("End", selection: Binding(get: { endedAt }, set: { model.setEnd($0) }))
                    .swipeActions {
                        Button("Remove end time", role: .destructive) { model.setEnd(nil) }
                    }
            } else {
                Button("Add end time", systemImage: "clock") { model.addEndTime() }
            }
            Picker("Focus", selection: $model.draft.focus) {
                Text("Auto").tag(TrainingFocus?.none)
                ForEach(model.focusOptions) { option in
                    Text(option.name).tag(TrainingFocus?.some(option.value))
                }
            }
            TextField("Notes", text: $model.notesText, axis: .vertical)
                .lineLimit(1...5)
        }
    }
}

/// One exercise with its editable sets.
private struct EntrySection: View {
    let model: SessionEditorModel
    @Binding var entry: ExerciseEntry
    let onReplace: () -> Void

    var body: some View {
        Section {
            ForEach($entry.sets) { $set in
                let usesDuration = model.usesDuration(for: entry.exerciseID, set: set)
                let usesDistance = model.usesDistance(for: entry.exerciseID, set: set)
                SetEntryRow(number: SetNumberLabel(model.number(of: set.id, in: entry.id))) {
                    SetValueFields(
                        weight: Binding(
                            get: { model.weightUnit.value(fromKilograms: set.weightKg) },
                            set: { set.weightKg = model.weightUnit.kilograms(from: $0) }
                        ),
                        reps: $set.reps, rpe: $set.rpe,
                        showsRepsInReserve: model.showsRepsInReserve && !usesDuration,
                        weightUnit: model.weightUnit == .pounds ? "lb" : "kg",
                        weightAccessibilityLabel: model.weightUnit == .pounds
                            ? "Weight in pounds" : "Weight in kilograms",
                        duration: usesDuration ? $set.durationSeconds : nil,
                        distance: usesDistance ? $set.distanceMeters : nil
                    )
                } action: {
                    Menu {
                        if set.kind != .warmup {
                            ExecutionStandardOption(isChanged: Binding(
                                get: { set.differentExecutionStandard == true },
                                set: { set.differentExecutionStandard = $0 }
                            ))
                        }
                        Picker("Set type", selection: $set.kind) {
                            ForEach(model.setKindOptions) { option in
                                Text(option.name).tag(option.value)
                            }
                        }
                    } label: {
                        Text(set.kind.badge ?? "–")
                            .font(.caption.weight(.semibold))
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Set type")
                    .accessibilityValue(
                        set.kind == .warmup ? Text(set.kind.displayName) :
                            Text(set.kind.displayName) + Text(verbatim: ", ") +
                            ExecutionStandardOption.accessibilityState(
                                isChanged: set.differentExecutionStandard == true
                            )
                    )
                    .accessibilityIdentifier("history.set.options")
                }
                .swipeActions {
                    Button("Delete", role: .destructive) { model.removeSet(set.id, from: entry.id) }
                }
                if set.kind != .warmup && set.differentExecutionStandard == true {
                    ExecutionStandardExplanation()
                }
            }
            Button("Add set", systemImage: "plus") { model.addSet(to: entry.id) }
            TextField(
                "Notes",
                text: Binding(
                    get: { model.notesText(of: entry.id) },
                    set: { model.setNotes($0, of: entry.id) }
                ),
                axis: .vertical
            )
            .lineLimit(1...4)
        } header: {
            HStack {
                Text(model.name(of: entry.exerciseID))
                Spacer()
                Menu {
                    Toggle("Counts for progression", isOn: $entry.countsForProgression)
                    Button("Replace exercise", systemImage: "arrow.left.arrow.right", action: onReplace)
                    Button("Move up", systemImage: "arrow.up") { model.moveExercise(entry.id, by: -1) }
                        .disabled(!model.canMoveUp(entry.id))
                    Button("Move down", systemImage: "arrow.down") { model.moveExercise(entry.id, by: 1) }
                        .disabled(!model.canMoveDown(entry.id))
                    Button("Remove exercise", systemImage: "trash", role: .destructive) {
                        model.removeExercise(entry.id)
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Exercise options")
            }
        }
    }
}
