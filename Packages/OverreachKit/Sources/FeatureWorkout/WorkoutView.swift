import DesignSystem
import Domain
import PresentationKit
import SwiftUI
import WorkoutPresentation

// Views only: layout, styling and navigation. Targets, texts and decisions come from `WorkoutPresentation`
// (ADR-0014), so this file can be redesigned freely.

/// The Train tab: start a session, empty or from a routine, and log it.
public struct WorkoutView: View {
    @State private var model: WorkoutModel
    @State private var routines: RoutinesModel
    @State private var routineEditor: RoutineEditorModel?
    @State private var loadAdjustmentExercise: DraftExercise?
    @State private var isPickingExercise = false
    @State private var isConfirmingDiscard = false
    @State private var discardCount = 0
    @State private var isShowingGuide = false
    @State private var isReorderingExercises = false
    @State private var isShorteningSession = false

    public init(model: WorkoutModel, routines: RoutinesModel) {
        _model = State(initialValue: model)
        _routines = State(initialValue: routines)
    }

    public var body: some View {
        NavigationStack {
            Group {
                if model.isPreparingSession {
                    LoadingState("Preparing workout…")
                } else if model.isSavingSession && !model.isSessionActive {
                    LoadingState("Saving workout…")
                } else if model.isSessionActive {
                    SessionList(
                        model: model, isPickingExercise: $isPickingExercise, isReordering: $isReorderingExercises,
                        onAdjustLoad: { loadAdjustmentExercise = $0 }
                    )
                        .disabled(model.isSavingSession)
                } else if model.needsDraftRecovery {
                    WorkoutRecoveryView(model: model) { isConfirmingDiscard = true }
                } else {
                    StartSessionView(
                        routines: routines,
                        notice: model.draftNotice,
                        onStartEmpty: { model.start() },
                        onStart: { routine in Task { await model.start(routine) } },
                        onEdit: { routineEditor = routines.editor(for: $0) },
                        onReturn: { routine, days in
                            Task { await model.start(routine, returnAfterBreakDays: days) }
                        }
                    )
                }
            }
            .navigationTitle("Train")
            .inlineTitle(model.isSessionActive)
            .toolbar { toolbar }
            .sheet(isPresented: $isPickingExercise) {
                ExercisePicker(
                    items: model.exerciseChoices.map(PickerItem.init),
                    onPick: { id in Task { await model.add(exerciseID: id) } },
                    createForm: { name, finish in
                        NewExerciseForm(
                            model: model.newExercise(named: name),
                            onCreated: { exercise in Task { await model.addCreated(exercise) } },
                            onUseExisting: { id in Task { await model.add(exerciseID: id) } },
                            finish: finish
                        )
                    }
                )
                // Exercises may have been created since this screen first appeared.
                .task { await model.load() }
            }
            .sheet(isPresented: Binding(
                get: { model.routinePreview != nil },
                set: { if !$0 { model.cancelRoutinePreview() } }
            )) {
                if let preview = model.routinePreview {
                    RoutinePreviewSheet(preview: preview, model: model)
                }
            }
            .sheet(item: $loadAdjustmentExercise) { exercise in
                NavigationStack {
                    EquipmentLoadView(model: model, exercise: exercise)
                }
            }
            .sheet(item: $model.summary) { report in
                let change = report.routineVolumeChange
                SessionReportSheet(
                    content: SessionReportContent(report, pilotResults: model.adjustmentPilotResults),
                    volumeLabel: change?.label,
                    originalSets: change?.originalSets ?? 0, combinedSets: change?.combinedSets ?? 0
                ) { sets in
                    guard let change else { return false }
                    return await model.applyVolumeChange(change, sets: sets)
                }
            }
            .sheet(item: $routineEditor) { editor in
                RoutineEditorView(model: editor)
            }
            .sheet(isPresented: $isShorteningSession) {
                ShorterSessionSheet(model: model)
            }
            .sheet(isPresented: $isShowingGuide) {
                SetLoggingGuide(showsRepsInReserve: Binding(
                    get: { model.showsRepsInReserve },
                    set: { showsRIR in Task { await model.setEffortScale(showsRIR ? .repsInReserve : .rpe) } }
                ))
            }
            .confirmationDialog(
                "Discard this session?", isPresented: $isConfirmingDiscard, titleVisibility: .visible
            ) {
                Button("Discard", role: .destructive) {
                    if model.discard() { discardCount += 1 }
                }
            }
            .confirmationDialog(
                "Some exercises are unfinished", isPresented: $model.isConfirmingUnfinished, titleVisibility: .visible
            ) {
                Button("Save without counting them") { Task { await model.finish(countingUnfinished: false) } }
                Button("Count them anyway") { Task { await model.finish(countingUnfinished: true) } }
                Button("Keep training", role: .cancel) {}
            } message: {
                Text(model.unfinishedExplanation)
            }
            .task {
                await model.load()
                await routines.load()
            }
            // A finished session moves the plan on to its next session.
            .onChange(of: model.isSessionActive) { _, isActive in
                if !isActive {
                    isReorderingExercises = false
                    Task { await routines.load() }
                }
            }
            // Progression settings and routines may have changed in another tab (e.g. imported from an AI).
            .onAppear {
                Task {
                    await model.applySettingsChanges()
                    await routines.load()
                }
            }
        }
        .haptic(.completed, trigger: model.summary?.id) { _, new in new != nil }
        .haptic(.completed, trigger: discardCount)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if model.isSessionActive && !model.isPreparingSession {
            // Help and focus stay one tap away, so the first set leads the screen.
            ToolbarItem(placement: .cancellationAction) {
                Menu {
                    Button("How to log sets", systemImage: "questionmark.circle") { isShowingGuide = true }
                    if model.canUndoShortening {
                        Button("Undo shorter session", systemImage: "arrow.uturn.backward") {
                            model.undoShorterSession()
                        }
                    } else {
                        Button("Shorten this session", systemImage: "clock") { isShorteningSession = true }
                            .disabled(model.exercises.isEmpty)
                    }
                    Button("Reorder exercises", systemImage: "arrow.up.arrow.down") { isReorderingExercises = true }
                        .disabled(model.exercises.count < 2)
                    Picker(selection: Binding(
                        get: { model.sessionFocus },
                        set: { focus in Task { await model.setSessionFocus(focus) } }
                    )) {
                        Text("Auto").tag(TrainingFocus?.none)
                        ForEach(model.focusOptions) { option in
                            Text(option.name).tag(TrainingFocus?.some(option.value))
                        }
                    } label: {
                        Label("Session focus", systemImage: "scope")
                    }
                    .pickerStyle(.menu)
                    Divider()
                    Button("Discard", systemImage: "trash", role: .destructive) { isConfirmingDiscard = true }
                } label: {
                    Label("Session options", systemImage: "ellipsis.circle")
                        .labelStyle(.iconOnly)
                }
                .disabled(model.isSavingSession)
            }
            ToolbarItem(placement: .confirmationAction) {
                if isReorderingExercises {
                    Button("Done") { isReorderingExercises = false }
                } else if model.isSavingSession {
                    ProgressView()
                        .accessibilityLabel("Saving workout…")
                } else {
                    Button("Finish") { Task { await model.requestFinish() } }
                }
            }
        } else if !model.needsDraftRecovery && !model.isPreparingSession && !model.isSavingSession {
            ToolbarItem(placement: .primaryAction) {
                Button("New routine", systemImage: "plus") { routineEditor = routines.newEditor() }
            }
        }
    }
}

private struct WorkoutRecoveryView: View {
    let model: WorkoutModel
    let onDiscard: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.large) {
                Card {
                    VStack(alignment: .leading, spacing: Spacing.medium) {
                        SectionHeader(Text("Saved workout draft"), font: .title2.weight(.bold))
                        if let name = model.recoverableWorkoutName, let start = model.recoverableWorkoutStart {
                            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                                Text(name).font(.headline)
                                Text(start, format: .dateTime.day().month().year().hour().minute())
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                        if let message = model.draftErrorMessage {
                            StatusLabel(title: message, tone: .caution)
                        }
                        if model.isRecoveringDraft {
                            LoadingState()
                        } else if model.canResumeWorkout {
                            Button {
                                Task { await model.resumeSavedWorkout() }
                            } label: {
                                Label("Resume workout", systemImage: "play.fill")
                            }
                            .buttonStyle(PrimaryButtonStyle(activity: .strength))
                        } else {
                            Button(action: model.retryDraftAccess) {
                                Label("Try again", systemImage: "arrow.clockwise")
                            }
                            .buttonStyle(PrimaryButtonStyle())
                        }
                    }
                }
                Button(role: .destructive, action: onDiscard) {
                    Text("Discard saved workout")
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .disabled(model.isRecoveringDraft)
            }
            .padding(Spacing.medium)
        }
    }
}

/// The exercises and sets of the session in progress, bound directly to the model.
private struct SessionList: View {
    @Bindable var model: WorkoutModel
    @Binding var isPickingExercise: Bool
    @Binding var isReordering: Bool
    let onAdjustLoad: (DraftExercise) -> Void
    @State private var progressionExercise: DraftExercise.ID?
    @State private var drag: ReorderDrag<DraftExercise.ID>?
    /// Whether the cards were opened by holding an exercise, so letting go closes them again.
    @State private var isHoldReordering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { proxy in
            // The sets stay on screen under the cards: the finger that held an exercise keeps dragging.
            ZStack {
                exerciseList
                    .scrollDisabled(isReordering)
                if isReordering {
                    ReorderCardList(items: model.exercises, drag: drag) { exercise in
                        ExerciseOrderCard(model: model, exercise: exercise)
                    }
                    .background(.background)
                    .transition(.opacity)
                }
            }
            .reordersOnLongPress(isCollapsed: isReordering, drag: $drag) { _ in
                if !isReordering {
                    isHoldReordering = true
                    isReordering = true
                }
            } onEnd: { dropped in
                if let dropped { model.moveExercise(dropped.id, toIndex: dropped.target) }
                guard isHoldReordering else { return }
                isHoldReordering = false
                isReordering = false
                if let dropped { proxy.scrollTo(dropped.id, anchor: .top) }
            }
        }
        .animation(reduceMotion ? nil : .default, value: isReordering)
        // Confirms the long press switched to reordering, and each place passed while dragging.
        .haptic(.modeChanged, trigger: isReordering) { _, isOn in isOn }
        .haptic(.selected, trigger: drag?.target) { old, new in old != nil && new != nil }
        .sheet(isPresented: Binding(
            get: { progressionExercise != nil },
            set: { if !$0 { progressionExercise = nil } }
        )) {
            if let id = progressionExercise {
                ProgressionPicker(model: model, exerciseID: id)
            }
        }
        .keyboardDoneButton()
        .safeAreaInset(edge: .bottom) {
            if model.rest.isActive {
                RestTimerView(model: model.rest)
            }
        }
    }

    private var exerciseList: some View {
        List {
            Text(model.sessionName)
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            // Failures and what fixes them stay above the sets.
            if let message = model.draftErrorMessage {
                InlineNotice(Text(verbatim: message), tone: .caution, retry: model.retryDraftAccess)
            }
            if let message = model.errorMessage {
                InlineNotice(
                    Text(verbatim: message), tone: .critical,
                    retry: model.canRetryFinish ? { Task { await model.requestFinish() } } : nil
                )
            }
            if model.canUndoShortening {
                VStack(alignment: .leading) {
                    Text("Shorter session applied to this workout only.")
                    Button("Undo shorter session") { model.undoShorterSession() }
                }
            }
            if let deload = model.deloadNotice {
                Label(deload, systemImage: "arrow.down.right.circle.fill")
                    .foregroundStyle(.tint)
            }
            Section {
                PairingControls(
                    choices: model.pairChoices, rows: model.pairRows,
                    onPair: { model.pair($0, confirmed: $1) },
                    onUpdate: model.updatePair, onUnpair: model.unpair)
            }
            if let notice = model.pairNotice {
                Text(notice).font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(model.pairRows) { pair in
                Section {
                    Text(pair.title).font(.headline)
                    if let next = model.nextPairedSet(pair.id) {
                        Text(next.title).font(.headline)
                        let exercise = model.exercises[next.exerciseIndex]
                        Text(model.targetSummary(for: exercise).targetLine).font(.subheadline)
                        Text(model.targetSummary(for: exercise).lastTimeLine).font(.subheadline)
                        SetRow(
                            number: next.number, set: $model.exercises[next.exerciseIndex].sets[next.setIndex],
                            showsRepsInReserve: model.showsRepsInReserve, weightUnit: model.weightUnit,
                            usesDuration: false, usesDistance: false,
                            onEffortChange: { model.setEffort($0, for: next.setID, in: next.exerciseID) },
                            onDoneChange: { model.setDone($0, set: next.setID, in: next.exerciseID) }
                        )
                        Button("Skip this set") { model.skipPairedSet(pair.id) }
                    } else {
                        Text("No pending paired sets")
                    }
                    Button("Undo skipped sets") { model.undoPairSkips(pair.id) }
                    Text("Edit or undo completed sets in the exercise below.").font(.footnote)
                }
            }
            ForEach($model.exercises) { $exercise in
                let tone: StatusTone? = exercise.isComplete ? .completed(.strength) : nil
                let middle = CardRowBackground(tone: tone, position: .middle)
                Section {
                    HStack {
                        // Holding the name and dragging reorders (`reordersOnLongPress`); the menu moves it too.
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            Text(exercise.name).font(.headline)
                            if exercise.isComplete {
                                StatusLabel(title: L10n.text("Done"), tone: .completed(.strength)).font(.footnote)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                        .reorderHandle(exercise.id)
                        .id(exercise.id)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityHint("Touch and hold, then drag, to reorder")
                        .accessibilityAction(named: "Reorder exercises") {
                            if model.exercises.count > 1 { isReordering = true }
                        }
                        Menu {
                            Picker("Exercise focus", selection: Binding(
                                get: { exercise.declaredFocus },
                                set: { focus in Task { await model.setFocus(focus, of: exercise.id) } }
                            )) {
                                Text("Same as the session").tag(TrainingFocus?.none)
                                ForEach(model.focusOptions) { option in
                                    Text(option.name).tag(TrainingFocus?.some(option.value))
                                }
                            }
                            .pickerStyle(.menu)
                            Button("Move up", systemImage: "arrow.up") { model.moveExercise(exercise.id, by: -1) }
                                .disabled(!model.canMoveExercise(exercise.id, by: -1))
                            Button("Move down", systemImage: "arrow.down") { model.moveExercise(exercise.id, by: 1) }
                                .disabled(!model.canMoveExercise(exercise.id, by: 1))
                            Button("Use last time's values", systemImage: "clock.arrow.circlepath") {
                                model.useLastTime(for: exercise.id)
                            }
                            .disabled(!exercise.canUseLastTime)
                            Button("Remove exercise", systemImage: "trash", role: .destructive) {
                                model.removeExercise(exercise.id)
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Exercise options")
                    }
                    .listRowBackground(CardRowBackground(tone: tone, position: .first))
                    .listRowSeparator(.hidden, edges: .top)
                    if let guidance = exercise.performanceGuidance {
                        Text(guidance)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .listRowBackground(middle)
                    } else {
                        TargetSummaryView(summary: model.targetSummary(for: exercise))
                            .listRowBackground(middle)
                        if exercise.usesNonComparableWeight {
                            Text("We'll log these sets and leave them out of your weight progression.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .listRowBackground(middle)
                        }
                    }
                    if exercise.canAdjustLoad {
                        Button {
                            onAdjustLoad(exercise)
                        } label: {
                            Label("Load unavailable", systemImage: "slider.horizontal.3")
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("workout.adjust.load")
                        .listRowBackground(middle)
                    }
                    if let offer = model.progressionOffer(for: exercise.id) {
                        Button {
                            model.clearProgressionSaveError()
                            progressionExercise = exercise.id
                        } label: {
                            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                                Label("Choose progression", systemImage: "chart.line.uptrend.xyaxis")
                                Text(offer.lastSession)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .listRowBackground(middle)
                    }
                    let adjustment = model.nextSetAdjustment(for: exercise.id)
                    ForEach($exercise.sets) { $set in
                        if set.isSkipped == true {
                            Text("Skipped").foregroundStyle(.secondary)
                        }
                        if let row = adjustment?.setID == set.id ? adjustment
                            : model.appliedNextSetAdjustment(for: set.id, in: exercise.id) {
                            NextSetAdjustmentRow(adjustment: row) {
                                model.applyNextSetAdjustment(row, to: exercise.id)
                            } applyMatching: {
                                model.applyNextSetAdjustment(row, to: exercise.id, matching: true)
                            } keep: {
                                model.keepNextSetTarget(row, in: exercise.id)
                            } undo: {
                                model.undoNextSetAdjustment(row, in: exercise.id)
                            }
                            .listRowBackground(middle)
                        }
                        SetRow(
                            number: exercise.number(of: set.id), set: $set,
                            showsRepsInReserve: model.showsRepsInReserve, weightUnit: model.weightUnit,
                            usesDuration: exercise.usesDuration, usesDistance: exercise.usesDistance,
                            onEffortChange: { model.setEffort($0, for: set.id, in: exercise.id) }
                        ) { isDone in
                            model.setDone(isDone, set: set.id, in: exercise.id)
                        }
                            .listRowBackground(middle)
                            .swipeActions {
                                Button("Delete", role: .destructive) {
                                    model.removeSet(set.id, from: exercise.id)
                                }
                            }
                    }
                    // Both adds sit under the sets they extend, so neither hides in a menu.
                    AdaptiveStack {
                        Button {
                            model.addSet(to: exercise.id)
                        } label: {
                            Label("Add set", systemImage: "plus")
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if !exercise.usesDuration {
                            Button {
                                model.addWarmUp(to: exercise.id)
                            } label: {
                                Label(exercise.addWarmUpTitle, systemImage: "flame")
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                        }
                    }
                    .buttonStyle(.borderless)
                    .listRowBackground(middle)
                    TextField("Notes", text: $exercise.notes, axis: .vertical)
                        .lineLimit(1...4)
                        .listRowBackground(CardRowBackground(tone: tone, position: .last))
                        .listRowSeparator(.hidden, edges: .bottom)
                } footer: {
                    // Optional advice comes after the first exercise's sets, not before them.
                    if exercise.id == model.exercises.first?.id, let tip = model.generalWarmUpTip {
                        Label(tip, systemImage: Symbols.walk)
                    }
                }
            }
            if model.exercises.isEmpty {
                Text("Add an exercise to see its target from your history.").foregroundStyle(.secondary)
            }
            Button("Add exercise", systemImage: "plus.circle.fill") { isPickingExercise = true }
            Section {
                Toggle("Auto-adjust pending sets", isOn: $model.autoAdjustPendingSets)
            } footer: {
                Text("For this workout, apply eligible changes to the next untouched set. Review or undo each change.")
            }
            Section("Session notes") {
                TextField("How did it go? Sleep, energy, anything worth remembering.", text: $model.sessionNotes,
                          axis: .vertical)
                    .lineLimit(2...6)
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

/// An exercise reduced to its name and size, so any exercise can be dragged anywhere without scrolling past sets.
/// VoiceOver moves it with actions, as the exercise menu does.
private struct ExerciseOrderCard: View {
    let model: WorkoutModel
    let exercise: DraftExercise

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text(exercise.name).font(.headline)
                Text(exercise.collapsedSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Move up") { model.moveExercise(exercise.id, by: -1) }
        .accessibilityAction(named: "Move down") { model.moveExercise(exercise.id, by: 1) }
    }
}

private struct ProgressionPicker: View {
    let model: WorkoutModel
    let exerciseID: DraftExercise.ID
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let offer = model.progressionOffer(for: exerciseID) {
                    Text(offer.lastSession).font(.subheadline.monospacedDigit())
                    if let note = offer.note {
                        Text(note).font(.footnote).foregroundStyle(.secondary)
                    }
                    Section {
                        ForEach(offer.options) { option in
                            Button {
                                Task {
                                    if await model.chooseProgression(option, for: exerciseID) { dismiss() }
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                                    Text(option.title).font(.headline)
                                    Text(option.detail).font(.subheadline).foregroundStyle(.secondary)
                                    Text(option.preview).font(.subheadline.monospacedDigit()).foregroundStyle(.primary)
                                }
                                .padding(.vertical, Spacing.xSmall)
                            }
                        }
                    } footer: {
                        Text("Choosing an option updates today's sets and saves the method for this exercise.")
                    }
                    .disabled(model.isSavingProgression)
                }
                if model.isSavingProgression {
                    ProgressView("Saving progression…")
                }
                if let message = model.progressionSaveError {
                    InlineNotice(Text(message), tone: .critical)
                }
            }
            .navigationTitle("Choose progression")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .inlineTitle(true)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }.disabled(model.isSavingProgression)
                }
            }
        }
        .interactiveDismissDisabled(model.isSavingProgression)
    }
}

/// The engine's target and status for one exercise, with reasons and their evidence level.
private struct TargetSummaryView: View {
    let summary: TargetSummary

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: Spacing.small) {
                if !summary.isStalled, let explanation = summary.statusExplanation {
                    Text(explanation)
                }
                ForEach(Array(summary.reasons.enumerated()), id: \.offset) { Text($0.element) }
                if !summary.stallSuggestions.isEmpty {
                    Text("Stalled — try, in order:").bold()
                    ForEach(Array(summary.stallSuggestions.enumerated()), id: \.offset) { Text($0.element) }
                }
                ReadingLinks(items: summary.readings.map(ReadingLinkItem.init))
            }
            .font(.subheadline)
            .foregroundStyle(.primary)
        } label: {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                AdaptiveStack {
                    Text(summary.targetLine).font(.subheadline.monospacedDigit())
                    if let status = summary.status {
                        if summary.isStalled {
                            StatusLabel(title: status, tone: .caution)
                                .font(.caption.weight(.semibold))
                        } else {
                            Text(status)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Label(summary.lastTimeLine, systemImage: "clock.arrow.circlepath")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(summary.focusLine)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                // A stall is shown with its reason without opening the details.
                if summary.isStalled, let explanation = summary.statusExplanation {
                    Text(explanation)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

private struct NextSetAdjustmentRow: View {
    let adjustment: NextSetAdjustment
    let apply: () -> Void
    let applyMatching: () -> Void
    let keep: () -> Void
    let undo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            Text(adjustment.title).font(.subheadline.weight(.semibold))
            if let detail = adjustment.detail {
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            AdaptiveStack {
                if adjustment.isApplied {
                    Button("Undo", action: undo).frame(minHeight: 44)
                } else {
                    if adjustment.canApply {
                        Button("Apply", action: apply).frame(minHeight: 44)
                    }
                    Button("Keep target", action: keep).frame(minHeight: 44)
                }
            }
            .buttonStyle(.borderless)
            if adjustment.canApplyToMatchingSets {
                Button("Apply to matching pending sets", action: applyMatching)
                    .frame(minHeight: 44)
                    .buttonStyle(.borderless)
            }
        }
    }
}

private struct SetRow: View {
    let number: Int
    @Binding var set: DraftSet
    let showsRepsInReserve: Bool
    let weightUnit: WeightUnit
    let usesDuration: Bool
    let usesDistance: Bool
    let onEffortChange: (Double?) -> Void
    let onDoneChange: (Bool) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var completionIdentifier: String {
        let prefix = set.isWarmUp ? "workout.set.done.warmup" : "workout.set.done.working"
        return prefix + "." + String(number)
    }

    var body: some View {
        SetEntryRow(number: SetNumberLabel(number, isWarmUp: set.isWarmUp)) {
            SetValueFields(
                weight: Binding(
                    get: { weightUnit.value(fromKilograms: set.weightKg) },
                    set: { set.editWeight(weightUnit.kilograms(from: $0)) }
                ),
                reps: Binding(get: { set.reps }, set: { set.editReps($0) }),
                rpe: Binding(get: { set.rpe }, set: onEffortChange),
                showsRepsInReserve: showsRepsInReserve && !usesDuration,
                weightUnit: weightUnit == .pounds ? "lb" : "kg",
                weightAccessibilityLabel: weightUnit == .pounds ? "Weight in pounds" : "Weight in kilograms",
                duration: usesDuration ? $set.durationSeconds : nil, distance: usesDistance ? $set.distanceMeters : nil,
                showsWeight: !usesDuration || usesDistance
            )
        } action: {
            Toggle(isOn: Binding(get: { set.isDone }, set: onDoneChange)) {
                Label("Set \(number) done", systemImage: set.isDone ? "checkmark.circle.fill" : "circle")
                    .labelStyle(.iconOnly)
                    .font(.title3)
                    // A short checkmark transition; Reduce Motion keeps the haptic and drops the animation.
                    .contentTransition(.symbolEffect(.replace))
                    .animation(reduceMotion ? nil : .snappy, value: set.isDone)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .toggleStyle(.button)
            .accessibilityIdentifier(completionIdentifier)
            // Confirms completion without looking at the screen.
            .haptic(.completed, trigger: set.isDone) { _, isDone in isDone }
        }
    }
}

extension View {
    /// Leave more vertical room for logging when the session is active.
    @ViewBuilder
    func inlineTitle(_ isInline: Bool) -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(isInline ? .inline : .large)
        #else
        self
        #endif
    }
}

extension PickerItem {
    init(_ choice: ExerciseChoice) {
        self.init(id: choice.id, title: choice.name, searchTerms: choice.searchTerms)
    }
}
