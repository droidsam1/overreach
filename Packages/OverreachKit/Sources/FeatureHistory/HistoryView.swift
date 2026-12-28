import DesignSystem
import Domain
import DomainDisplay
import HistoryPresentation
import PresentationKit
import SwiftUI

// Views only: layout, styling and navigation. Texts, e1RM and decisions come from `HistoryPresentation`
// (ADR-0014), so this file can be redesigned freely.

/// How History is shown. Purely visual, so the view keeps it.
private enum HistoryLayout: String {
    case list, calendar
}

/// Strength and runs in a timeline or a month calendar, with steps in the calendar.
public struct HistoryView: View {
    @State private var deletionCount = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: HistoryModel
    @AppStorage("history.layout") private var layout = HistoryLayout.list

    private let onOpenTrain: () -> Void

    private var searchPlacement: SearchFieldPlacement {
        #if os(iOS)
        .navigationBarDrawer(displayMode: .always)
        #else
        .automatic
        #endif
    }

    public init(model: HistoryModel, onOpenTrain: @escaping () -> Void) {
        _model = State(initialValue: model)
        self.onOpenTrain = onOpenTrain
    }

    public var body: some View {
        NavigationStack {
            Group {
                switch layout {
                case .list: activityList
                case .calendar: HistoryCalendarView(history: model)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                Group {
                    if typeSize.isAccessibilitySize {
                        layoutPicker
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    } else {
                        layoutPicker
                            .pickerStyle(.segmented)
                    }
                }
                .padding(.horizontal, Spacing.medium)
                .padding(.vertical, Spacing.small)
                .background(.bar)
            }
            .navigationTitle("History")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.large)
            #endif
            .haptic(.completed, trigger: deletionCount)
            .task(id: scenePhase) { if scenePhase == .active { await model.load() } }
        }
    }

    private var layoutPicker: some View {
        Picker("Show as", selection: $layout) {
            Text("List").tag(HistoryLayout.list)
            Text("Calendar").tag(HistoryLayout.calendar)
        }
    }

    private var activityList: some View {
        let companions = model.walkCompanionDetails
        return List {
            filters
            if let last = model.lastTime {
                lastTimeCard(last)
            }
            if let warning = model.storageWarning {
                StatusLabel(title: warning, tone: .caution)
            }
            if let message = model.errorMessage {
                InlineNotice(Text(message), tone: .critical) { Task { await model.load() } }
            }
            if let warning = model.runWarning {
                StatusLabel(title: warning, tone: .caution)
            }
            RunMatchReviewLink(history: model, calendar: false)
            StrengthMatchReviewLink(history: model, calendar: false)
            ForEach(model.rows) { row in
                switch row {
                case let .session(summary):
                    NavigationLink {
                        SessionDetailView(model: model, sessionID: summary.id)
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                            Image(systemName: Symbols.strength)
                                .foregroundStyle(ActivityPalette.strength)
                                .accessibilityHidden(true)
                            SessionRow(summary: summary, showsSources: true)
                        }
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            Task { if await model.delete(summary.id) { deletionCount += 1 } }
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                case let .recording(recording):
                    NavigationLink {
                        RecordedStrengthDetail(recording: recording, model: model)
                    } label: {
                        RecordedStrengthRow(recording: recording)
                    }
                case let .run(run):
                    NavigationLink {
                        HistoryRunDetail(run: run, history: model)
                    } label: {
                        HistoryRunRow(run: run)
                    }
                case let .walk(walk):
                    HistoryWalkRow(walk: walk, companion: companions[walk.id]) {
                        model.answerWalk(walk.id, withDog: $0)
                    }
                case let .cardio(activity):
                    CardioActivityRow(activity: activity)
                }
            }
            if model.isLoading && model.rows.isEmpty {
                LoadingState()
            } else if model.showsEmptyState {
                VStack(spacing: Spacing.small) {
                    ListEmptyState(
                        title: "No activities yet", systemImage: Symbols.history,
                        description: Text("Finished workouts and runs from connected sources appear here.")
                    )
                    Button("Open Train", action: onOpenTrain)
                        .buttonStyle(PrimaryButtonStyle())
                }
                .listRowSeparator(.hidden)
            } else if model.showsFilteredEmptyState {
                VStack(spacing: Spacing.small) {
                    ListEmptyState(title: "No matching activities", systemImage: "line.3.horizontal.decrease.circle")
                    Button("Clear search and filters") { model.clearFilters() }
                        .buttonStyle(SecondaryButtonStyle())
                }
                .listRowSeparator(.hidden)
            }
        }
        .refreshable { await model.load() }
        .searchable(
            text: $model.searchText,
            placement: searchPlacement,
            prompt: "Search exercises, runs, sources"
        )
    }

    private func lastTimeCard(_ last: LastExerciseResult) -> some View {
        NavigationLink {
            SessionDetailView(model: model, sessionID: last.sessionID)
        } label: {
            Card {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    SectionHeader(Text("Last time"))
                    Text(last.exerciseName).font(.title3.weight(.semibold))
                    Text(last.date, format: .dateTime.weekday().day().month().year())
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                    ForEach(Array(last.sets.enumerated()), id: \.offset) { _, set in
                        Text(set).font(.subheadline.monospacedDigit())
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private var filters: some View {
        Menu {
            Picker("Activity type", selection: $model.activityFilter) {
                ForEach(HistoryActivityFilter.allCases) { filter in
                    Text(filter.title).tag(filter)
                }
            }
            Picker("Source", selection: $model.sourceFilter) {
                Text("All sources").tag(DataSourceKind?.none)
                ForEach(model.sourceOptions) { option in
                    Text(option.name).tag(DataSourceKind?.some(option.value))
                }
            }
            if model.hasFilters {
                Button("Clear filters", systemImage: "arrow.counterclockwise") { model.clearFilters() }
            }
        } label: {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Label("Filters", systemImage: "line.3.horizontal.decrease.circle")
                if model.hasFilters {
                    Text(model.filterSummary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
    }
}

/// Presents a selected strength session's report without changing the caller's navigation path.
public struct HistorySessionReportPresenter: View {
    @Bindable private var model: HistoryModel
    @Binding private var isPresented: Bool

    public init(model: HistoryModel, isPresented: Binding<Bool>) {
        self.model = model
        _isPresented = isPresented
    }

    public var body: some View {
        Color.clear
            .sheet(
                isPresented: $isPresented,
                onDismiss: { model.report = nil }, content: {
                    if let report = model.report {
                        SessionReportSheet(
                            content: SessionReportContent(report),
                            feedback: model.feedbackSection(report)
                        )
                    }
                }
            )
    }
}

struct SessionRow: View {
    let summary: SessionSummary
    var showsSources = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            Text(summary.title).font(.headline)
            if showsSources {
                Text(summary.date, format: .dateTime.day().month().year())
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }
            Text(summary.exerciseList)
                .font(.subheadline)
            Text(summary.statsLine())
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.primary)
            if showsSources {
                ForEach(summary.rotationLabels, id: \.self) { rotation in
                    Text(rotation).font(.subheadline).foregroundStyle(.primary)
                }
                Text(summary.sourceText)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// One session's sets, with an Edit button. Reads the session from the model so it reflects saved edits.
public struct SessionDetailView: View {
    @Bindable var model: HistoryModel
    let sessionID: UUID
    let highlightedSetID: UUID?
    @State private var saveCount = 0
    @State private var editor: SessionEditorModel?

    public init(model: HistoryModel, sessionID: UUID, highlightedSetID: UUID? = nil) {
        self.model = model
        self.sessionID = sessionID
        self.highlightedSetID = highlightedSetID
    }

    public var body: some View {
        if let detail = model.detail(for: sessionID) {
            ScrollViewReader { scroll in
                content(detail)
                    .onAppear {
                        if let highlightedSetID { scroll.scrollTo(highlightedSetID, anchor: .center) }
                    }
            }
                .toolbar {
                    Button("View summary", systemImage: "doc.text") {
                        Task { await model.showReport(for: sessionID) }
                    }
                    Button("Save as routine", systemImage: "square.and.arrow.down") {
                        Task { await model.saveAsRoutine(sessionID: sessionID) }
                    }
                    Button("Edit") { editor = model.makeEditor(forSessionID: sessionID) }
                }
                .haptic(.completed, trigger: saveCount)
                .sheet(item: $editor) { editor in
                    SessionEditorView(model: editor) { session in
                        model.didSave(session)
                        saveCount += 1
                    }
                }
                .sheet(item: $model.report) { report in
                    let change = report.routineVolumeChange
                    SessionReportSheet(
                        content: SessionReportContent(report),
                        feedback: model.feedbackSection(report), volumeLabel: change?.label,
                        originalSets: change?.originalSets ?? 0, combinedSets: change?.combinedSets ?? 0
                    ) { sets in
                        guard let change else { return false }
                        return await model.applyVolumeChange(change, sets: sets)
                    }
                }
                .alert(
                    model.routineNotice ?? "",
                    isPresented: Binding(
                        get: { model.routineNotice != nil },
                        set: { if !$0 { model.clearRoutineNotice() } }
                    )
                ) {
                    Button("OK", role: .cancel) {}
                }
        } else {
            ContentUnavailableView("Session not found", systemImage: "calendar.badge.exclamationmark")
        }
    }

    private func content(_ detail: SessionDetail) -> some View {
        List {
            SessionDetailHeader(
                activity: .strength, title: detail.name, date: detail.startedAt,
                metrics: [
                    SummaryMetric(label: L10n.text("Sets"), value: detail.workingSets),
                    SummaryMetric(label: L10n.text("Volume"), value: detail.volume),
                    detail.durationSeconds.map {
                        SummaryMetric(
                            label: L10n.text("Duration"),
                            value: Duration.seconds($0)
                                .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
                        )
                    }
                ].compactMap { $0 }
            )
            ForEach(detail.entries) { entry in
                Section(entry.name) {
                    ForEach(entry.sets) { set in
                        AdaptiveStack {
                            Text("\(set.number)").foregroundStyle(.secondary)
                            Text(set.text).font(.subheadline).foregroundStyle(.primary).monospacedDigit()
                            Spacer()
                            if let estimate = set.estimatedOneRepMax {
                                Text(estimate).font(.subheadline).foregroundStyle(.primary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(set.id == highlightedSetID ? .isSelected : [])
                        .listRowBackground(set.id == highlightedSetID ? Color.accentColor.opacity(0.12) : nil)
                        .id(set.id)
                    }
                    if let notes = entry.notes {
                        Text(notes).font(.subheadline).foregroundStyle(.primary)
                    }
                    if !entry.countsForProgression {
                        InlineNotice(Text("Unfinished: not counted for progression"), tone: .caution)
                    }
                }
            }
            SessionInfo(detail: detail)
            if let recording = detail.recording {
                RecordedStrengthMetrics(recording: recording)
                Section {
                    Button("Undo strength match") {
                        model.separateStrengthMatch(for: sessionID)
                    }
                }
            }
        }
        .navigationTitle(detail.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// Sources, focus and notes of a session.
private struct SessionInfo: View {
    let detail: SessionDetail

    var body: some View {
        Section {
            ForEach(detail.rotationLabels, id: \.self) { Text($0) }
            LabeledContent("Sources", value: detail.sourceText)
            if let focus = detail.focus {
                LabeledContent("Focus", value: focus)
            }
            if let notes = detail.notes {
                Text(notes).font(.callout)
            }
        }
    }
}
