import DesignSystem
import Domain
import PlanPresentation
import PresentationKit
import SwiftUI

struct HybridCalendarView: View {
    let model: PlanModel
    var onOpenCompletedTraining: (CompletedTrainingCalendarRow.Reference) -> Void = { _ in }
    @State private var selectedWeek: Date
    @State private var runEditor: RunningCalendarDraft?
    @State private var strengthEditor: StrengthCalendarDraft?
    @State private var occurrenceReview: HybridCalendarRow?
    @State private var editAfterReview: HybridCalendarRow?

    init(
        model: PlanModel,
        initialDay: CalendarDay? = nil,
        onOpenCompletedTraining: @escaping (CompletedTrainingCalendarRow.Reference) -> Void = { _ in }
    ) {
        self.model = model
        self.onOpenCompletedTraining = onOpenCompletedTraining
        let calendar = Calendar.current
        let date = initialDay?.startDate(in: calendar) ?? .now
        _selectedWeek = State(initialValue: calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date)
    }

    var body: some View {
        let calendar = Calendar.current
        let week = calendar.dateInterval(of: .weekOfYear, for: selectedWeek)
        let start = week?.start ?? selectedWeek
        let end = week?.end ?? calendar.date(byAdding: .day, value: 7, to: start) ?? start
        let range = Date.FormatStyle(date: .abbreviated, time: .omitted, calendar: calendar)
        let plannedRows = model.calendarRows(inWeekStarting: start)
        let isCurrentWeek = model.isCurrentCalendarWeek(start)
        let completedTraining = isCurrentWeek ? model.completedTrainingCalendarRows : []
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.medium) {
                if let message = model.errorMessage {
                    InlineNotice(Text(message), tone: .critical)
                }
                Card {
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        HStack {
                            Button("Previous week", systemImage: "chevron.left") {
                                selectedWeek = calendar.date(byAdding: .weekOfYear, value: -1, to: start) ?? start
                            }
                            .labelStyle(.iconOnly)
                            .frame(minWidth: 44, minHeight: 44)
                            .accessibilityLabel(Text("Previous week"))
                            Spacer()
                            Text("\(start.formatted(range)) – \(end.addingTimeInterval(-1).formatted(range))")
                                .font(.headline).multilineTextAlignment(.center)
                            Spacer()
                            Button("Next week", systemImage: "chevron.right") {
                                selectedWeek = calendar.date(byAdding: .weekOfYear, value: 1, to: start) ?? start
                            }
                            .labelStyle(.iconOnly)
                            .frame(minWidth: 44, minHeight: 44)
                            .accessibilityLabel(Text("Next week"))
                        }
                        if calendar.compare(start, to: .now, toGranularity: .weekOfYear) != .orderedSame {
                            Button("Current week") {
                                selectedWeek = calendar.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
                            }
                        }
                        SectionHeader(Text("Scheduled training"))
                        PlanWeekStrip(
                            days: model.calendarWeekDays(inWeekStarting: start),
                            details: model.weekDayDetails(inWeekStarting: start)
                        )
                        if isCurrentWeek, let pending = model.pendingBlockStrength {
                            PendingBlockStrengthLabel(row: pending)
                        }
                        if plannedRows.isEmpty {
                            Text("No scheduled training this week.")
                                .font(.subheadline).foregroundStyle(.primary)
                        } else {
                            rows(plannedRows)
                        }
                    }
                }
                if !completedTraining.isEmpty {
                    Card {
                        VStack(alignment: .leading, spacing: Spacing.small) {
                            SectionHeader(Text("Completed this week"))
                            ForEach(completedTraining) { session in
                                Button { onOpenCompletedTraining(session.reference) } label: {
                                    CalendarRowLabel(
                                        title: session.title, date: session.date, status: nil,
                                        symbol: session.symbol, activity: session.isRun ? .run : .strength,
                                        isRest: false
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(Spacing.medium)
        }
        .navigationTitle("Hybrid calendar")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Add strength day", systemImage: Symbols.strength) {
                        strengthEditor = model.editStrengthEntry()
                    }
                    if model.showsRunningCalendar {
                        Button("Add running day", systemImage: Symbols.run) { runEditor = model.editRunningEntry() }
                    }
                } label: {
                    Label("Add training day", systemImage: "plus")
                }
            }
        }
        .task { await model.loadCalendarRoutines() }
        .task(id: start) { await model.loadCalendarWeek(starting: start) }
        .onChange(of: model.calendarReadRevision) {
            Task { await model.loadCalendarWeek(starting: start) }
        }
        .calendarEditors(model: model, run: $runEditor, strength: $strengthEditor)
        .sheet(item: $occurrenceReview, onDismiss: openPendingEdit) { row in
            NavigationStack {
                PlannedOccurrenceDetail(title: row.title, date: row.date, detail: model.occurrenceDetail(for: row))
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

    private func rows(_ rows: [HybridCalendarRow]) -> some View {
        CalendarRows(rows: rows, review: $occurrenceReview)
            .buttonStyle(.plain)
    }

    private func openPendingEdit() {
        guard let row = editAfterReview else { return }
        editAfterReview = nil
        switch row {
        case let .run(run): runEditor = model.editRunningEntry(run.entry)
        case let .strength(strength): strengthEditor = model.editStrengthEntry(strength.entry)
        }
    }
}

struct PendingBlockStrengthLabel: View {
    let row: PendingBlockStrengthRow

    var body: some View {
        CalendarRowLabel(
            title: row.title, date: row.dateRange, status: row.status,
            symbol: Symbols.strength, activity: .strength, isRest: false
        )
    }
}

/// Dated sessions and rest days, each opening its editor (where the date can be moved). Shared by Plan's next
/// sessions and the full calendar.
struct CalendarRows: View {
    let rows: [HybridCalendarRow]
    @Binding var review: HybridCalendarRow?

    var body: some View {
        ForEach(rows) { row in
            switch row {
            case let .run(run):
                Button { review = row } label: {
                    CalendarRowLabel(
                        title: run.title, date: run.date, status: run.status,
                        symbol: Symbols.run, activity: .run, isRest: row.isRest, warning: run.ceilingWarning
                    )
                }
            case let .strength(strength):
                Button { review = row } label: {
                    CalendarRowLabel(
                        title: strength.title, date: strength.date, status: nil,
                        symbol: Symbols.strength, activity: .strength, isRest: row.isRest
                    )
                }
            }
        }
    }
}

private struct CalendarRowLabel: View {
    let title: String
    let date: String
    let status: String?
    let symbol: String
    let activity: ActivityKind
    let isRest: Bool
    var warning: String?

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).foregroundStyle(.primary)
                Text(date).font(.subheadline).foregroundStyle(.primary)
                if isRest { Text("Planned rest").font(.subheadline).foregroundStyle(.primary) }
                if let status { Text(status).font(.subheadline).foregroundStyle(.primary) }
                if let warning {
                    InlineNotice(Text(warning), tone: .caution)
                }
            }
        } icon: {
            IconTile(symbolName: isRest ? Symbols.rest : symbol, color: isRest ? ActivityPalette.rest : activity.color)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// The editors the calendar rows open, as sheets.
    func calendarEditors(
        model: PlanModel, run: Binding<RunningCalendarDraft?>, strength: Binding<StrengthCalendarDraft?>
    ) -> some View {
        sheet(item: run) { draft in
            RunningCalendarEntryView(model: model, draft: draft)
        }
        .sheet(item: strength) { draft in
            StrengthCalendarEntryView(model: model, draft: draft)
        }
    }
}

struct StrengthCalendarEntryView: View {
    let model: PlanModel
    @State private var draft: StrengthCalendarDraft
    @Environment(\.dismiss) private var dismiss
    @State private var confirmRemoval = false

    init(model: PlanModel, draft: StrengthCalendarDraft) {
        self.model = model
        _draft = State(initialValue: draft)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let message = model.errorMessage {
                    InlineNotice(Text(message), tone: .critical)
                }
                DatePicker("Date", selection: $draft.date, displayedComponents: .date)
                Picker("Routine", selection: $draft.routineID) {
                    Text("Strength rest day").tag(nil as UUID?)
                    ForEach(model.strengthRoutineOptions(for: draft)) { option in
                        Text(option.name).tag(Optional(option.value))
                    }
                }
                if !draft.isNew {
                    Button("Remove strength day", role: .destructive) { confirmRemoval = true }
                        .disabled(model.isSavingProfile)
                }
            }
            .navigationTitle("Strength day")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { if await model.saveStrengthEntry(draft) { dismiss() } } }
                        .disabled(!model.canSaveStrengthEntry(draft))
                }
            }
            .confirmationDialog("Remove this planned day?", isPresented: $confirmRemoval, titleVisibility: .visible) {
                Button("Remove strength day", role: .destructive) {
                    Task { if await model.removeStrengthEntry(draft.id) { dismiss() } }
                }
            }
        }
    }
}
