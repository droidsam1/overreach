import DesignSystem
import Domain
import PresentationKit
import SwiftUI
import WorkoutPresentation

// Views only: layout, styling and navigation. Rules and texts come from `WorkoutPresentation` (ADR-0014).

/// What Train shows before a workout starts.
struct StartSessionView: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    let routines: RoutinesModel
    let notice: String?
    let onStartEmpty: () -> Void
    let onStart: (Routine) -> Void
    let onEdit: (UUID) -> Void
    let onReturn: (Routine, Int) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.large) {
                notices
                if let next = routines.upNext {
                    nextSession(next)
                } else if !routines.historyUnavailable, let progress = routines.calendarStrengthProgress {
                    Text(progress).font(.subheadline.monospacedDigit())
                }
                if emptySessionIsPrimary {
                    emptySession
                    routineCards
                } else {
                    routineCards
                    emptySession
                }
            }
            .padding(Spacing.medium)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .refreshable { await routines.load() }
    }

    @ViewBuilder private var notices: some View {
        if notice != nil || routines.errorMessage != nil || routines.historyMessage != nil {
            VStack(alignment: .leading, spacing: Spacing.small) {
                if let notice {
                    StatusLabel(title: notice, tone: .positive)
                }
                if let message = routines.historyMessage {
                    InlineNotice(Text(verbatim: message), tone: .caution, retry: { Task { await routines.load() } })
                }
                if let message = routines.errorMessage {
                    InlineNotice(
                        Text(verbatim: message), tone: .critical,
                        retry: routines.canRetryLoad ? { Task { await routines.load() } } : nil
                    )
                }
            }
        }
    }

    private func nextSession(_ next: UpNextRow) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                AdaptiveStack(verticalAlignment: .top, spacing: Spacing.medium) {
                    IconTile(symbolName: "calendar.badge.clock", color: .accentColor)
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text("Up next in your plan").font(.subheadline).foregroundStyle(.secondary)
                        SectionHeader(Text(verbatim: next.title), font: .title2.weight(.bold))
                        Text(next.detail).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                if let progress = next.weekProgress {
                    Text(progress).font(.subheadline.monospacedDigit())
                }
                if !next.exerciseList.isEmpty {
                    Text(next.exerciseList).font(.subheadline).foregroundStyle(.secondary)
                }
                Button { onStart(next.routine) } label: {
                    Label("Start workout", systemImage: "play.fill")
                }
                .buttonStyle(PrimaryButtonStyle(activity: .strength))
            }
        }
    }

    @ViewBuilder private var routineCards: some View {
        if !routines.routines.isEmpty || !routines.planChecks.isEmpty || routines.showsEmptyHint {
            VStack(alignment: .leading, spacing: Spacing.large) {
                if routines.sections.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        SectionHeader(Text("Routines"), font: .title3.weight(.semibold))
                        ForEach(routines.rows) { routineCard($0, isActive: true) }
                    }
                }
                ForEach(routines.sections) { section in
                    RoutineSectionView(section: section) { row in
                        routineCard(row, isActive: !section.startsCollapsed)
                    }
                }
                if routines.showsEmptyHint {
                    Text("Create one with +, or save a past session as a routine from History.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if !routines.planChecks.isEmpty {
                    Card {
                        DisclosureGroup("Plan check") {
                            VStack(alignment: .leading, spacing: Spacing.medium) {
                                ForEach(routines.planChecks) { check in
                                    PlanCheckView(check: check) {
                                        Task { await routines.accept(check) }
                                    }
                                }
                                if let days = routines.returnAfterBreakDays, let next = routines.upNext {
                                    Button("Preview return workout") { onReturn(next.routine, days) }
                                        .buttonStyle(SecondaryButtonStyle())
                                }
                            }
                            .padding(.top, Spacing.small)
                        }
                    }
                }
            }
        }
    }

    /// A routine card. Routines not in use now keep a muted tile so the ones in use stand out.
    private func routineCard(_ row: RoutineRow, isActive: Bool) -> some View {
        Card {
            AdaptiveStack {
                Button {
                    onStart(row.routine)
                } label: {
                    AdaptiveStack(verticalAlignment: .top, spacing: Spacing.small) {
                        IconTile(symbolName: "play.fill", color: isActive ? .accentColor : .secondary)
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            HStack(spacing: Spacing.small) {
                                Text(row.name).font(.headline).foregroundStyle(.primary)
                                if let badge = row.badge {
                                    Text(badge)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Color.accentColor)
                                        .padding(.horizontal, Spacing.small)
                                        .padding(.vertical, 2)
                                        .background(Color.accentColor.opacity(0.15), in: Capsule())
                                }
                            }
                            if !row.exerciseList.isEmpty {
                                Text(row.exerciseList)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                            }
                            if !row.caption.isEmpty {
                                Text(verbatim: row.caption).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Starts this session")
                Menu {
                    Button("Edit", systemImage: "pencil") { onEdit(row.id) }
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        Task { await routines.delete(row.id) }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Routine options")
            }
        }
    }

    private var emptySessionIsPrimary: Bool {
        routines.upNext == nil && routines.routines.isEmpty
    }

    private var emptySession: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            if emptySessionIsPrimary {
                Button(action: onStartEmpty) {
                    Label("Start empty session", systemImage: "plus.circle.fill")
                }
                .buttonStyle(PrimaryButtonStyle(activity: .strength))
            } else {
                Button(action: onStartEmpty) {
                    Label("Start empty session", systemImage: "plus.circle.fill")
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
            }
            Text("Targets come from your history.").font(.footnote).foregroundStyle(.secondary)
        }
    }
}

/// Name, focus and ordered exercises of a routine, presented as a sheet.
struct RoutineEditorView: View {
    @Bindable var model: RoutineEditorModel
    @Environment(\.dismiss) private var dismiss
    @State private var isPickingExercise = false

    var body: some View {
        NavigationStack {
            Form {
                if let message = model.errorMessage {
                    InlineNotice(Text(message), tone: .critical)
                }
                Section {
                    TextField("Name", text: $model.name)
                        .accessibilityLabel(Text("Routine name"))
                    Picker("Focus", selection: $model.focus) {
                        Text("Auto").tag(TrainingFocus?.none)
                        ForEach(model.focusOptions) { option in
                            Text(option.name).tag(TrainingFocus?.some(option.value))
                        }
                    }
                }
                Section {
                    ForEach(model.exerciseRows) { row in
                        Text(row.name)
                    }
                    .onDelete { model.removeExercises(at: $0) }
                    .onMove { model.moveExercises(from: $0, to: $1) }
                    Button("Add exercise", systemImage: "plus.circle.fill") { isPickingExercise = true }
                } header: {
                    Text("Exercises")
                } footer: {
                    Text("Weights and reps are suggested from your history when you start.")
                }
                Section {
                    PairingControls(
                        choices: model.pairChoices, rows: model.pairRows,
                        onPair: { model.pair($0, confirmed: $1) },
                        onUpdate: model.updatePair, onUnpair: model.unpair)
                }
                Section {
                    DisclosureGroup("Review strength-priority order") {
                        Text("Keep power, skill, warm-ups and intentional order. Review only if earlier work can move.")
                            .font(.footnote)
                        Toggle("Earlier work can move", isOn: $model.earlierWorkCanMove)
                        Button("Review exercise order") { Task { await model.reviewOrder() } }
                            .disabled(!model.earlierWorkCanMove)
                        if let reason = model.orderReason {
                            Text(reason)
                            Text("Priority placement is a heuristic. Multiple priorities keep their relative order.")
                                .font(.footnote).foregroundStyle(.secondary)
                            DisclosureGroup("Current order") {
                                ForEach(model.exerciseRows) { Text($0.name) }
                            }
                            Text("Proposed order").font(.headline)
                            ForEach(model.proposedOrderRows) { Text($0.name) }
                            Text("Only order changes. Prescriptions and warm-up settings stay with each exercise.")
                                .font(.footnote)
                            Button("Apply order to draft") { model.applyOrder() }
                            Button("Keep current order") { model.declineOrder() }
                        }
                        if let message = model.orderMessage { Text(message) }
                    }
                }
            }
            #if os(iOS)
            .environment(\.editMode, .constant(.active))
            #endif
            .navigationTitle(model.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task { if await model.save() { dismiss() } }
                    }
                    .disabled(!model.canSave)
                }
            }
            .sheet(isPresented: $isPickingExercise) {
                ExercisePicker(
                    items: model.exerciseChoices.map(PickerItem.init),
                    onPick: { model.addExercise(id: $0) },
                    createForm: { name, finish in
                        NewExerciseForm(
                            model: model.newExercise(named: name),
                            onCreated: { model.addCreated($0) },
                            onUseExisting: { model.addExercise(id: $0) },
                            finish: finish
                        )
                    }
                )
                .task { await model.reloadCatalog() }
            }
        }
    }
}

/// One group of routines: a header and its cards, folded at first when the group is not in use now.
private struct RoutineSectionView<RowContent: View>: View {
    let section: RoutineSection
    let card: (RoutineRow) -> RowContent
    @State private var isExpanded: Bool

    init(section: RoutineSection, @ViewBuilder card: @escaping (RoutineRow) -> RowContent) {
        self.section = section
        self.card = card
        _isExpanded = State(initialValue: !section.startsCollapsed)
    }

    var body: some View {
        if section.startsCollapsed {
            DisclosureGroup(isExpanded: $isExpanded) {
                cards.padding(.top, Spacing.small)
            } label: {
                header
            }
        } else {
            VStack(alignment: .leading, spacing: Spacing.small) {
                header
                cards
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            switch section.kind {
            case .current:
                Label(section.title, systemImage: "bolt.fill")
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
            case .upcoming:
                Label(section.title, systemImage: "calendar")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
            case .other, .dormant:
                SectionHeader(Text(verbatim: section.title), font: .headline)
            }
            if let detail = section.detail {
                Text(verbatim: detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private var cards: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            ForEach(section.rows) { card($0) }
        }
    }
}

/// A proposed change to the plan: what, why (with the evidence level) and, when it changes the plan, a button.
private struct PlanCheckView: View {
    let check: PlanCheckRow
    let onAccept: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            InlineNotice(Text(check.text), tone: .caution)
            Text(check.reason)
                .font(.footnote)
                .foregroundStyle(.secondary)
            ReadingLinks(items: check.readings.map(ReadingLinkItem.init))
            ForEach(check.dosePreview, id: \.self) { line in
                Text(line).font(.footnote).foregroundStyle(.secondary)
            }
            if let action = check.actionTitle {
                Button(action, action: onAccept)
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(.vertical, Spacing.xSmall)
    }
}

extension ReadingLinkItem {
    /// The display values of a curated reading (ADR-0030).
    init(_ reading: Reading) {
        self.init(url: reading.url, title: reading.title, detail: reading.detail(), note: reading.note)
    }
}
