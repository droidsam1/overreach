import DesignSystem
import Domain
import PlanPresentation
import PresentationKit
import SwiftUI

// Views only: layout, styling and navigation. Goal rules, texts and options come from `PlanPresentation`
// (ADR-0014), so this file can be redesigned freely.

/// What is coming up and how to change it: the next sessions and the calendar, the current block, the goal summary
/// and the plan for the coming months (ADR-0013). Progress lives in Recovery & Progress.
public struct PlanView<Assistant: View, Progress: View>: View {
    @State private var model: PlanModel
    @State private var runEditor: RunningCalendarDraft?
    @State private var strengthEditor: StrengthCalendarDraft?
    @State private var occurrenceReview: HybridCalendarRow?
    @State private var editAfterReview: HybridCalendarRow?
    @Binding private var suggestedRun: RunningCalendarDraft?
    @Binding private var showsWeekReplan: Bool
    private let assistant: Assistant
    private let progress: Progress
    private var openCompletedTraining: (CompletedTrainingCalendarRow.Reference) -> Void = { _ in }

    /// - Parameters:
    ///   - assistant: the Ask AI screen, opened from a row on this screen and from the block toolbar. Wired by the app.
    ///   - progress: where "View progress" goes (Recovery & Progress). Wired by the app.
    public init(
        model: PlanModel, suggestedRun: Binding<RunningCalendarDraft?> = .constant(nil),
        showsWeekReplan: Binding<Bool> = .constant(false),
        @ViewBuilder assistant: () -> Assistant, @ViewBuilder progress: () -> Progress
    ) {
        _model = State(initialValue: model)
        _suggestedRun = suggestedRun
        _showsWeekReplan = showsWeekReplan
        self.assistant = assistant()
        self.progress = progress()
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    if let message = model.errorMessage {
                        InlineNotice(Text(message), tone: .critical) { Task { await reload() } }
                    }
                    nextSessionCard
                    skillGoalCard
                    weekCard
                    planningPrompts
                    links
                }
                .padding(Spacing.medium)
            }
            .navigationTitle("Plan")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.large)
            #endif
            .haptic(.completed, trigger: model.savedChangeCount)
            .task { await reload() }
            .onChange(of: suggestedRun, initial: true) { _, draft in
                guard let draft else { return }
                runEditor = draft
                suggestedRun = nil
            }
            .refreshable { await reload() }
            .navigationDestination(isPresented: $showsWeekReplan) {
                WeekReplanView(model: model)
            }
            .calendarEditors(model: model, run: $runEditor, strength: $strengthEditor)
            .sheet(item: $occurrenceReview, onDismiss: openPendingOccurrenceEdit) { row in
                NavigationStack {
                    PlannedOccurrenceDetail(
                        title: row.title, date: row.date, detail: model.occurrenceDetail(for: row)
                    )
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) {
                            Button("Edit scheduled workout") {
                                editAfterReview = row
                                occurrenceReview = nil
                            }
                        }
                    }
                }
            }
        }
    }

    public func onOpenCompletedTraining(
        _ action: @escaping (CompletedTrainingCalendarRow.Reference) -> Void
    ) -> PlanView {
        var copy = self
        copy.openCompletedTraining = action
        return copy
    }

    @ViewBuilder private var skillGoalCard: some View {
        if !model.skillGoalRows.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    SectionHeader(Text("Skill goals"))
                    ForEach(model.skillGoalRows) { row in
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            Text(row.title).font(.headline)
                            Text(row.goal).font(.subheadline)
                            Text(row.progress).font(.footnote).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    @ViewBuilder private var planningPrompts: some View {
        let hasPrompts = model.pendingBlockStrength != nil || model.postMarathonReturnReview != nil
            || model.canUndoPostMarathonReturn || model.weekReplanDetails != nil || model.canUndoWeekReplan
            || model.maintenanceEditor() != nil || !model.pendingDeloadRows.isEmpty
            || model.undatedStrengthRemainingCount != nil
        if hasPrompts {
            Card {
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    SectionHeader(Text("Planning"))
                    if let pending = model.pendingBlockStrength {
                        PendingBlockStrengthLabel(row: pending)
                    }
                    if let count = model.undatedStrengthRemainingCount {
                        Text(L10n.format("{1} required strength sessions still need dates", count))
                            .font(.subheadline)
                        NavigationLink {
                            HybridCalendarView(model: model)
                        } label: {
                            NavigationCardRow(title: "Assign strength dates", symbolName: Symbols.strength)
                        }
                        .buttonStyle(.plain)
                    }
                    postMarathonReturnCard
                    postMarathonReturnUndo
                    weekReplanLink
                    if let editor = model.maintenanceEditor() {
                        NavigationLink {
                            MaintenanceView(model: editor)
                                .onDisappear { Task { await reload() } }
                        } label: {
                            NavigationCardRow(title: "Strength maintenance", symbolName: "calendar.badge.clock")
                        }
                        .buttonStyle(.plain)
                    }
                    if let row = model.pendingDeloadRows.first {
                        DeloadQuestionView(model: model, row: row)
                    }
                }
            }
        }
    }

    @ViewBuilder private var weekReplanLink: some View {
        if let details = model.weekReplanDetails {
            NavigationLink {
                WeekReplanView(model: model)
            } label: {
                NavigationCardRow(title: "Review week changes", symbolName: "calendar", detail: details.leadingReason)
            }
            .buttonStyle(.plain)
        } else if model.canUndoWeekReplan {
            NavigationLink {
                WeekReplanView(model: model)
            } label: {
                NavigationCardRow(title: "Week plan updated", symbolName: "calendar")
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder private var postMarathonReturnCard: some View {
        if let review = model.postMarathonReturnReview {
            Card(tone: .caution) {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    SectionHeader(Text("Post-marathon review"))
                    Text("This optional review covers the week after your confirmed road marathon.")
                        .font(.footnote)
                    Text("It is not a recovery deadline or clearance for hard training.")
                        .font(.footnote)
                    if !review.proposal.assessment.finishTimingKnown {
                        Text("The recording does not include an elapsed finish time; the calendar day is approximate.")
                            .font(.footnote)
                    }
                    ForEach(Array(review.proposal.assessment.options.enumerated()), id: \.offset) { _, option in
                        switch option {
                        case let .familiarEasy(minutes):
                            Text(minutes.map { L10n.format("Optional familiar easy outing: {1} min.", $0) }
                                ?? L10n.text("An optional familiar easy outing has no numeric dose."))
                                .font(.footnote)
                        case .comfortableWalkOrRest:
                            Text("A comfortable walk or rest is also an option.").font(.footnote)
                        case .restDay:
                            Text("Choose rest today; no extra outing is suggested.").font(.footnote)
                        }
                    }
                    if !review.proposal.easedRuns.isEmpty {
                        Text("Proposed easier sessions").font(.subheadline.weight(.semibold))
                        ForEach(review.proposal.easedRuns) { run in
                            let before = review.proposal.originalGoal.scheduledRuns.first { $0.id == run.id }
                            Text(L10n.format(
                                "{1} · {2} → Easy · {3} min", run.day.description,
                                before?.purpose.displayName ?? L10n.text("Planned run"), run.durationMinutes ?? 0
                            ))
                                .font(.footnote)
                        }
                    }
                    if !review.proposal.postponedRuns.isEmpty || !review.proposal.postponedStrength.isEmpty {
                        Text("Or postpone the hard sessions and choose new dates later in Plan.")
                            .font(.footnote)
                        ForEach(review.proposal.postponedRuns) { run in
                            Text(L10n.format("{1} · {2} → Postponed", run.day.description,
                                             run.purpose.displayName)).font(.footnote)
                        }
                        ForEach(review.proposal.postponedStrength, id: \.id) { change in
                            Text(L10n.format("{1} · Lower-body strength → Rest", change.day.description))
                                .font(.footnote)
                        }
                    }
                    if !review.proposal.assessment.conflicts.isEmpty {
                        Text("Other hard sessions remain on your plan for review:")
                            .font(.footnote.weight(.semibold))
                        ForEach(Array(review.proposal.assessment.conflicts.enumerated()), id: \.offset) { _, conflict in
                            switch conflict {
                            case let .hardRun(_, day, purpose):
                                Text(L10n.format("{1} · {2}", day.description, purpose.displayName))
                                    .font(.footnote)
                            case let .lowerBodyStrength(_, day):
                                Text(L10n.format("{1} · Lower-body strength", day.description)).font(.footnote)
                            }
                        }
                    }
                    Text(HealthAdviceText.disclaimer).font(.caption).foregroundStyle(.secondary)
                    if !review.proposal.easedRuns.isEmpty {
                        Button("Apply easier plan") {
                            Task { await model.applyPostMarathonReturn(alternative: .easier) }
                        }
                            .buttonStyle(PrimaryButtonStyle())
                    }
                    if !review.proposal.postponedRuns.isEmpty || !review.proposal.postponedStrength.isEmpty {
                        Button("Postpone hard sessions") {
                            Task { await model.applyPostMarathonReturn(alternative: .postpone) }
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                    Button("Keep current plan") { Task { await model.declinePostMarathonReturn() } }
                        .buttonStyle(SecondaryButtonStyle())
                }
                .disabled(model.isSavingProfile)
            }
        }
    }

    @ViewBuilder private var postMarathonReturnUndo: some View {
        if model.canUndoPostMarathonReturn {
            Button("Undo marathon return changes") { Task { await model.undoPostMarathonReturn() } }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(model.isSavingProfile)
        }
    }

    @ViewBuilder private var nextSessionCard: some View {
        if let row = model.nextSessionRows.first {
            switch row {
            case let .run(run):
                sessionCard(activity: .run, title: run.title, date: run.date) {
                    runEditor = model.editRunningEntry(run.entry)
                }
            case let .strength(strength):
                sessionCard(activity: .strength, title: strength.title, date: strength.date) {
                    strengthEditor = model.editStrengthEntry(strength.entry)
                }
            }
        } else if model.next != nil || (model.pendingBlockStrength == nil
                    && (model.showsHybridCalendar || model.isAnalysing)) {
            Card {
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    SectionHeader(Text("Next"))
                    if let next = model.next {
                        Text(next.headline).font(.title2.bold())
                        if !next.reasons.isEmpty {
                            DisclosureGroup("Why this recommendation?") {
                                ExplainedLines(lines: next.reasons)
                    Text(HealthAdviceText.disclaimer).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    } else if model.isAnalysing {
                        LoadingState("Analysing your history…")
                    } else {
                        Text("No dated sessions. Today follows your usual rotation until you schedule one.")
                            .foregroundStyle(.secondary)
                    }
                    if model.pendingBlockStrength == nil, let rotation = model.pendingRotationSummary {
                        Label(rotation, systemImage: "repeat").foregroundStyle(.secondary)
                    }
                    if model.showsHybridCalendar {
                        NavigationLink {
                            HybridCalendarView(model: model, onOpenCompletedTraining: openCompletedTraining)
                        } label: {
                            Text("Calendar").frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(PrimaryButtonStyle())
                    }
                }
            }
        }
    }

    /// The next dated session: the shared session summary card, then the one action.
    private func sessionCard(
        activity: ActivityKind, title: String, date: String, edit: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            SectionHeader(Text("Next dated session"))
            SessionDetailHeader(activity: activity, title: title, subtitle: date)
            Button(action: edit) {
                Text("Edit session").frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(PrimaryButtonStyle(activity: activity))
        }
    }

    @ViewBuilder private var weekCard: some View {
        let days = model.weekDays
        if !days.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    SectionHeader(Text("Your week"))
                    PlanWeekStrip(days: days)
                    if let week = model.progress?.week { progressLine(week) }
                    CalendarRows(
                        rows: model.calendarRows(inWeekStarting: Date.now), review: $occurrenceReview
                    )
                    ForEach(model.completedTrainingCalendarRows) { session in
                        Button { openCompletedTraining(session.reference) } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(session.title).foregroundStyle(.primary)
                                    Text(session.date).font(.subheadline).foregroundStyle(.primary)
                                }
                            } icon: {
                                IconTile(
                                    symbolName: session.symbol,
                                    color: session.isRun ? ActivityPalette.run : ActivityPalette.strength
                                )
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func progressLine(_ line: PlanProgress.Line) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            ProgressBar(
                segments: [.init(fraction: line.fraction, color: StatusTone.done.accent)],
                accessibilityLabel: line.accessibilityLabel, accessibilityValue: ""
            )
            .accessibilityHidden(true)
            Text(line.title).font(.subheadline).accessibilityLabel(Text(line.accessibilityLabel))
        }
    }

    private func reload() async {
        await model.load()
        await model.loadCalendarRoutines()
    }

    private func openPendingOccurrenceEdit() {
        guard let row = editAfterReview else { return }
        editAfterReview = nil
        switch row {
        case let .run(run): runEditor = model.editRunningEntry(run.entry)
        case let .strength(strength): strengthEditor = model.editStrengthEntry(strength.entry)
        }
    }

    private var links: some View {
        VStack(spacing: Spacing.small) {
            if model.showsHybridCalendar {
                NavigationLink {
                    HybridCalendarView(model: model, onOpenCompletedTraining: openCompletedTraining)
                } label: {
                    NavigationCardRow(title: "Calendar", symbolName: Symbols.history)
                }
            }
            NavigationLink {
                GoalEditView(model: model)
            } label: {
                NavigationCardRow(title: "Goal", symbolName: "target", detail: model.goalSummary)
            }
            NavigationLink {
                blockDetails
            } label: {
                NavigationCardRow(title: "Current block", symbolName: "square.stack", detail: model.currentBlockTitle)
            }
            if Progress.self != EmptyView.self {
                NavigationLink {
                    progress
                } label: {
                    NavigationCardRow(
                        title: "View progress", symbolName: "chart.line.uptrend.xyaxis", detail: model.progressSummary
                    )
                }
            }
            if Assistant.self != EmptyView.self {
                NavigationLink {
                    assistant
                } label: {
                    NavigationCardRow(
                        title: "Ask AI", symbolName: "bubble.left.and.text.bubble.right", detail: model.askAIDetail
                    )
                }
            }
        }
        .buttonStyle(.plain)
    }

    /// Level 2, "Current block": a summary card, what is worth a look, the muscle balance and a row to each place
    /// that changes the block or the plan. Cards, not a form (issue #441).
    private var blockDetails: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                if let message = model.errorMessage {
                    InlineNotice(Text(message), tone: .critical) { Task { await reload() } }
                }
                blockSummaryCard
                if !model.pendingDeloadRows.isEmpty { recentBreakCard }
                if !model.findingLines.isEmpty { worthALookCard }
                if !model.muscleBalanceRows.isEmpty { muscleBalanceCard }
                blockLinks
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.medium)
        }
        .navigationTitle("Current block")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if Assistant.self != EmptyView.self {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink {
                        assistant
                    } label: {
                        Label("Ask AI", systemImage: "bubble.left.and.text.bubble.right")
                    }
                    .labelStyle(.iconOnly)
                    .accessibilityLabel(Text("Ask AI"))
                }
            }
        }
    }

    private var blockSummaryCard: some View {
        let summary = model.blockSummary
        return PlanBlockSummaryCard(summary: summary)
    }

    private var recentBreakCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.small) {
                SectionHeader(Text("Recent break"))
                ForEach(model.pendingDeloadRows) { row in
                    DeloadQuestionView(model: model, row: row)
                }
            }
        }
    }

    private var worthALookCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                SectionHeader(Text("Worth a look"))
                ForEach(Array(model.findingLines.enumerated()), id: \.offset) { _, line in
                    HStack(alignment: .top, spacing: Spacing.small) {
                        Image(systemName: StatusTone.caution.symbolName)
                            .foregroundStyle(StatusTone.caution.accent)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            Text(line.text)
                            Text(line.evidence).font(.caption).foregroundStyle(.secondary)
                            ReadingLinks(items: line.readings.map(ReadingLinkItem.init))
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var muscleBalanceCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                SectionHeader(Text("Muscle balance"))
                ForEach(model.muscleBalanceRows) { row in
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            Text(row.text)
                            Text(row.evidenceText).font(.footnote).foregroundStyle(.secondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityElement(children: .combine)

                        Button {
                            model.dismissMuscleBalance(row.id)
                        } label: {
                            Text("Dismiss")
                                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(Text(row.dismissAccessibilityLabel))
                    }
                }
            }
        }
    }

    /// The remaining places of the block, one row each: the plan and next block, the goal, priorities.
    private var blockLinks: some View {
        VStack(spacing: Spacing.small) {
            NavigationLink {
                planAndNextBlock
            } label: {
                NavigationCardRow(
                    title: "Next block and plan", symbolName: Symbols.plan, detail: model.next?.headline
                )
            }
            NavigationLink {
                GoalEditView(model: model)
            } label: {
                NavigationCardRow(title: "Goal", symbolName: "target", detail: model.goalSummary)
            }
            if !model.specializationOptions.isEmpty {
                NavigationLink {
                    musclePriorities
                } label: {
                    NavigationCardRow(title: "Muscle priorities", symbolName: Symbols.strength, activity: .strength)
                }
            }
            if model.showsPriorityLifts {
                NavigationLink {
                    PriorityLiftsView(model: model)
                } label: {
                    NavigationCardRow(
                        title: "Priority lifts", symbolName: Symbols.strength,
                        detail: "\(model.priorityLiftCount)", activity: .strength
                    )
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var musclePriorities: some View {
        Form {
            Section {
                ForEach(model.specializationOptions, id: \.value) { option in
                    Toggle(
                        option.name,
                        isOn: Binding(
                            get: { model.specializedMuscles.contains(option.value) },
                            set: { _ in Task { await model.toggleSpecialization(option.value) } }
                        )
                    )
                    .disabled(model.isSavingProfile)
                }
            } footer: {
                Text("Choose muscles this block intentionally prioritizes.")
            }
        }
        .navigationTitle("Muscle priorities")
    }

    /// What comes after this block: the suggestion, the draft for the coming months and starting a new block.
    private var planAndNextBlock: some View {
        Form {
            if let next = model.next {
                Section("Next") {
                    if let continuation = next.continuation {
                        Text(continuation).font(.headline)
                    }
                    Text(next.headline)
                    ExplainedLines(lines: next.reasons)
                    Text(HealthAdviceText.disclaimer).font(.footnote).foregroundStyle(.secondary)
                }
            }
            planSection
            blockSection
        }
        .navigationTitle("Next block and plan")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private var blockSection: some View {
        Section {
            Picker("New block", selection: $model.newBlockFocus) {
                ForEach(model.focusOptions) { option in
                    Text(option.name).tag(option.value)
                }
            }
            Stepper("\(model.newBlockWeeks) weeks", value: $model.newBlockWeeks, in: model.newBlockWeeksRange)
            Button("Start this block today") {
                Task { await model.startNewBlock() }
            }
        } header: {
            Text("New block")
        } footer: {
            Text("Declaring a block tells the app a run of similar sessions is intentional.")
        }
    }

    private var planSection: some View {
        Section {
            ForEach(model.planRows) { row in
                AdaptiveStack {
                    Text(row.title)
                        .foregroundStyle(row.isDeload ? .secondary : .primary)
                    Spacer()
                    Text(row.start.formatted(.dateTime.day().month()))
                        .foregroundStyle(.secondary)
                    Text("\(row.weeks) wk").monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("Coming months")
        } footer: {
            Text("Optional template. Timing and low-stress weeks are heuristics, not detected fatigue.")
        }
    }
}

/// Goal, target date, priorities, running goal and the calendar: everything that changes what the plan aims at.
private struct PlanBlockSummaryCard: View {
    let summary: PlanBlockSummary

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Current block").font(.subheadline).foregroundStyle(.primary)
                Text(verbatim: summary.title).font(.title2.weight(.heavy))
                    .fixedSize(horizontal: false, vertical: true)
                if let line = summary.blockLine {
                    Text(verbatim: line).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
                if summary.hasBar {
                    ProgressBar(
                        segments: [
                            .init(fraction: summary.strengthSegment, color: ActivityPalette.strength),
                            .init(fraction: summary.runSegment, color: ActivityPalette.run),
                        ],
                        accessibilityLabel: summary.accessibilityLabel, accessibilityValue: ""
                    )
                    .accessibilityHidden(true)
                }
                if let line = summary.weekLine {
                    Text(verbatim: line)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: summary.accessibilityLabel))
    }
}

private struct GoalEditView: View {
    let model: PlanModel

    var body: some View {
        Form {
            if let message = model.errorMessage {
                InlineNotice(Text(message), tone: .critical)
            }
            Section {
                Picker("Goal", selection: Binding(
                    get: { model.goalKind },
                    set: { kind in Task { await model.setGoal(kind: kind) } }
                )) {
                    ForEach(model.goalOptions) { option in
                        Text(option.name).tag(option.value)
                    }
                }
                Toggle("Target date", isOn: Binding(
                    get: { model.hasTargetDate },
                    set: { isOn in Task { await model.setHasTargetDate(isOn) } }
                ))
                if model.hasTargetDate {
                    DatePicker(
                        "Date",
                        selection: Binding(
                            get: { model.targetDate },
                            set: { date in Task { await model.setTargetDate(date) } }
                        ),
                        displayedComponents: .date
                    )
                }
                if model.showsPriorityLifts {
                    NavigationLink("Priority lifts (\(model.priorityLiftCount))") {
                        PriorityLiftsView(model: model)
                    }
                }
                if model.showsDisciplinePriority {
                    Picker("Priority", selection: Binding(
                        get: { model.disciplinePriority },
                        set: { priority in Task { await model.setPriority(priority) } }
                    )) {
                        ForEach(model.priorityOptions) { option in
                            Text(option.name).tag(option.value)
                        }
                    }
                }
                if model.showsRunningPlan {
                    NavigationLink {
                        RunningPlanView(model: model)
                    } label: {
                        VStack(alignment: .leading) {
                            Text("Running goal")
                            if let summary = model.runningGoalSummary {
                                Text(summary).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if model.showsHybridCalendar {
                    NavigationLink("Hybrid calendar") {
                        HybridCalendarView(model: model)
                    }
                }
            }
        }
        .navigationTitle("Goal")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// Rule explanations, each with the strength of its evidence.
struct ExplainedLines: View {
    let lines: [ExplainedLine]

    var body: some View {
        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text(line.text)
                Text(line.evidence).font(.caption).foregroundStyle(.secondary)
                ReadingLinks(items: line.readings.map(ReadingLinkItem.init))
            }
        }
    }
}

private struct PriorityLiftsView: View {
    @Bindable var model: PlanModel

    var body: some View {
        List(model.priorityLiftRows) { row in
            Button {
                Task { await model.togglePriorityLift(row.id) }
            } label: {
                HStack {
                    Text(row.name)
                    Spacer()
                    if row.isSelected {
                        Image(systemName: "checkmark")
                    }
                }
            }
            .accessibilityAddTraits(row.isSelected ? .isSelected : [])
        }
        .overlay {
            if model.priorityLiftRows.isEmpty {
                ListEmptyState(query: model.priorityLiftSearch, title: "No exercises", systemImage: Symbols.strength)
            }
        }
        .searchable(text: $model.priorityLiftSearch)
        .navigationTitle("Priority lifts")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

extension PlanView where Assistant == EmptyView, Progress == EmptyView {
    public init(model: PlanModel) {
        self.init(model: model, assistant: { EmptyView() }, progress: { EmptyView() })
    }
}

extension ReadingLinkItem {
    /// The display values of a curated reading (ADR-0030).
    init(_ reading: Reading) {
        self.init(url: reading.url, title: reading.title, detail: reading.detail(), note: reading.note)
    }
}
