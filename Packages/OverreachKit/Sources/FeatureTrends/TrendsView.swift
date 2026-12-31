import DesignSystem
import PresentationKit
import SwiftUI
import TrendsPresentation

/// "Recovery & Progress": one row per section with a short summary, each opening its detail. Today's "View
/// recovery" opens the recovery detail and Plan's "View progress" the progress detail directly. Pushed inside the
/// caller's navigation stack, so going back keeps the caller in context.
public struct TrendsView<Progress: View>: View {
    @State private var model: RecoveryProgressModel
    private let section: RecoveryProgressModel.Section?
    private let progressSummary: String
    private let onOpenStrengthSession: (UUID) -> Void
    private let progress: Progress
    private let onConnectGarmin: () -> Void
    private let cycle: CycleModel?

    /// - Parameters:
    ///   - section: open this section's detail instead of the list of sections.
    ///   - progressSummary: the line under the Progress row.
    ///   - progress: the Progress detail. It comes from the Plan feature, so the app wires it.
    public init(
        model: RecoveryProgressModel, section: RecoveryProgressModel.Section? = nil,
        onOpenStrengthSession: @escaping (UUID) -> Void = { _ in },
        progressSummary: String = "", cycle: CycleModel? = nil,
        onConnectGarmin: @escaping () -> Void = {}, @ViewBuilder progress: () -> Progress
    ) {
        _model = State(initialValue: model)
        self.onOpenStrengthSession = onOpenStrengthSession
        self.section = section
        self.progressSummary = progressSummary
        self.progress = progress()
        self.onConnectGarmin = onConnectGarmin
        self.cycle = cycle
    }

    public var body: some View {
        Group {
            switch section {
            case .recovery: RecoveryDetail(model: model, onConnectGarmin: onConnectGarmin, linksToRecentLoad: true)
            case .recentLoad: RecentLoadDetail(model: model, onConnectGarmin: onConnectGarmin)
            case .progress:
                progress
            case nil: sections
            }
        }
        .task { await reload() }
        .refreshable { await reload() }
    }

    private func reload() async {
        await model.load()
        if section == nil {
            updateSectionHints()
            await cycle?.load()
        }
    }

    private func updateSectionHints() {
        model.updateSectionHints(includesProgress: Progress.self != EmptyView.self)
    }

    private var sections: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.large) {
                SourceStatus(model: model, onConnectGarmin: onConnectGarmin)
                if !model.hasLoaded {
                    LoadingState("Loading recovery…")
                }
                ForEach(model.newSectionHints, id: \.self) { hint in
                    Text(hint).font(.subheadline).foregroundStyle(.secondary)
                }
                if model.showsRecovery {
                    NavigationLink(destination: RecoveryDetail(model: model, onConnectGarmin: onConnectGarmin)) {
                        NavigationCardRow(
                            title: "Recovery", symbolName: Symbols.recovery, detail: model.recoverySummary
                        )
                    }
                }
                RecentLoadLink(model: model, onConnectGarmin: onConnectGarmin)
                if model.showsProgress, Progress.self != EmptyView.self {
                    NavigationLink(destination: progress) {
                        NavigationCardRow(
                            title: "Progress", symbolName: "chart.line.uptrend.xyaxis", detail: progressSummary
                        )
                    }
                    .accessibilityIdentifier("recovery.progress")
                }
                if let cycle { CycleLink(model: cycle) }
                if let hint = model.unlockHint {
                    ListEmptyState(title: "No data yet", systemImage: "chart.xyaxis.line", description: Text(hint))
                }
            }
            .buttonStyle(.plain)
            .padding(Spacing.medium)
        }
        .onChange(of: model.sectionHintCandidates) { updateSectionHints() }
        .navigationTitle("Recovery & Progress")
        #if os(iOS)
        .navigationBarTitleDisplayMode(section == nil ? .large : .inline)
        #endif
    }
}

extension TrendsView where Progress == EmptyView {
    public init(
        model: RecoveryProgressModel, section: RecoveryProgressModel.Section? = nil,
        onConnectGarmin: @escaping () -> Void = {}
    ) {
        self.init(model: model, section: section, onConnectGarmin: onConnectGarmin) { EmptyView() }
    }
}

private struct RecentLoadLink: View {
    let model: RecoveryProgressModel
    let onConnectGarmin: () -> Void

    var body: some View {
        if model.showsRecentLoad {
            NavigationLink(destination: RecentLoadDetail(model: model, onConnectGarmin: onConnectGarmin)) {
                NavigationCardRow(title: "Recent load", symbolName: "chart.bar", detail: model.recentLoadSummary)
            }
            .buttonStyle(.plain)
        }
    }
}

/// The row to the cycle screen, only with tracking on.
private struct CycleLink: View {
    let model: CycleModel

    var body: some View {
        switch model.state {
        case .loading, .trackingOff: EmptyView()
        case .ready, .failed:
            NavigationLink(destination: CycleView(model: model)) {
                NavigationCardRow(title: "Cycle", symbolName: "calendar", detail: model.summary)
            }
            .accessibilityIdentifier("recovery.cycle")
        }
    }
}

/// A source that failed, a workout read that failed and the way to retry or connect, shown above the data that did
/// load.
private struct SourceStatus: View {
    let model: RecoveryProgressModel
    let onConnectGarmin: () -> Void

    var body: some View {
        if model.showsFailure || model.trainingReadNote != nil {
            InlineNotice(
                Text("Some recovery readings may be missing. Available readings are still shown."),
                tone: model.showsFailure ? .critical : .caution,
                retry: { Task { await model.load() } }
            )
            .disabled(model.isLoading)
            if model.showsFailure {
                ForEach(model.failureLines, id: \.self) { Text($0).font(.footnote).textSelection(.enabled) }
            }
            if let note = model.trainingReadNote {
                Text(note).font(.footnote).foregroundStyle(.secondary)
            }
        }
        if model.showsConnectGarmin {
            Button("Connect your Garmin", systemImage: "applewatch.radiowaves.left.and.right", action: onConnectGarmin)
                .buttonStyle(SecondaryButtonStyle())
        }
    }
}

private struct RecoveryDetail: View {
    let model: RecoveryProgressModel
    let onConnectGarmin: () -> Void
    var linksToRecentLoad = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                SourceStatus(model: model, onConnectGarmin: onConnectGarmin)
                if !model.hasLoaded {
                    LoadingState("Loading…")
                }
                if linksToRecentLoad {
                    RecentLoadLink(model: model, onConnectGarmin: onConnectGarmin)
                }
                if model.hasNoReadings {
                    ListEmptyState(
                        title: "No readings yet", systemImage: Symbols.recovery,
                        description: Text("Connect Apple Health or Garmin to see recovery readings.")
                    )
                } else {
                    ForEach(model.readings) { reading in
                        ReadingCard(reading: reading)
                    }
                }
                if model.weeklySleep != nil || model.sleepOpportunity.reading != nil
                    || model.sleepOpportunity.step == .saved {
                    WeeklySleepCardView(card: model.weeklySleep, opportunity: model.sleepOpportunity)
                }
                if let timing = model.sleepTiming { SleepTimingCardView(card: timing) }
                if let response = model.personalRunHRV { PersonalRunHRVCardView(card: response) }
                if let observations = model.observations { RecoveryObservationsView(card: observations) }
                if model.showsRecoveryTrends { TrendSection(model: model, charts: model.recoveryCharts) }
            }
            .padding(Spacing.medium)
        }
        .navigationTitle("Recovery")
        .navigationBarTitleDisplayModeInline()
    }
}

private struct ReadingCard: View {
    let reading: RecoveryReading

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.small) {
                SectionHeader(Text(reading.title)) {
                    Text(reading.value)
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(reading.isAvailable ? .primary : .secondary)
                }
                Text(reading.summary).font(.subheadline).foregroundStyle(.secondary)
                if !reading.details.isEmpty {
                    DisclosureGroup("Source and coverage") {
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            ForEach(reading.details, id: \.self) { Text($0) }
                        }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, Spacing.xSmall)
                    }
                    .font(.subheadline)
                }
            }
        }
    }
}

private struct WeeklySleepCardView: View {
    let card: WeeklySleepCard?
    let opportunity: SleepOpportunityModel

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Sleep this week").font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(card?.rows ?? []) { row in
                    LabeledContent(row.label, value: row.value).font(.subheadline)
                }
                if opportunity.reading == nil, let tip = card?.tip {
                    Text(tip).font(.subheadline)
                }
                if let footnote = card?.footnote {
                    Text(footnote).font(.footnote).foregroundStyle(.secondary)
                }
                SleepOpportunityView(model: opportunity)
            }
        }
    }
}

private struct SleepTimingCardView: View {
    let card: SleepTimingCard

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Sleep and training times").font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(card.rows) { row in
                    LabeledContent(row.label, value: row.value).font(.subheadline)
                }
                if let summary = card.summary {
                    Text(summary).font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(card.observations) { observation in
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text(observation.text).font(.subheadline)
                        Text(observation.evidenceText).font(.footnote).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                Text(card.footnote).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

private struct PersonalRunHRVCardView: View {
    let card: PersonalRunHRVCard

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("HRV after comparable runs").font(.headline).accessibilityAddTraits(.isHeader)
                Text(card.summary).font(.subheadline)
                Text(card.spread).font(.subheadline).foregroundStyle(.secondary)
                Text(card.limitation).font(.footnote).foregroundStyle(.secondary)
                DisclosureGroup("Source and coverage") {
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text(card.coverage)
                        Text(card.screening)
                        Text(card.evidence)
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, Spacing.xSmall)
                }
                .font(.subheadline)
            }
        }
    }
}

private struct RecentLoadDetail: View {
    let model: RecoveryProgressModel
    let onConnectGarmin: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                SourceStatus(model: model, onConnectGarmin: onConnectGarmin)
                if !model.hasLoaded {
                    LoadingState("Loading…")
                } else if !model.showsRecentLoad {
                    ListEmptyState(
                        title: "No data yet", systemImage: "chart.bar",
                        description: Text("Log a workout to see how your recent load compares.")
                    )
                }
                if let load = model.weeklyLoad {
                    WeeklyLoadCard(load: load)
                } else if let gap = model.weeklyLoadGap {
                    Card {
                        Text(gap).font(.subheadline).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                ForEach(model.loadRows) { row in
                    LoadCard(row: row)
                }
                if !model.muscleBalanceRows.isEmpty {
                    Card {
                        DisclosureGroup("Muscle balance") {
                            ForEach(model.muscleBalanceRows) { row in
                                VStack(alignment: .leading, spacing: Spacing.small) {
                                    Text(row.text)
                                    if let running = row.runningContext { Text(running) }
                                    Text(row.evidenceText).font(.footnote).foregroundStyle(.secondary)
                                    Button("Dismiss") { model.dismissMuscleBalance(row.id) }
                                        .buttonStyle(.borderless)
                                        .frame(minHeight: 44)
                                        .accessibilityHint(Text(row.text))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, Spacing.small)
                            }
                        }
                    }
                }
                if model.showsLoadTrends { TrendSection(model: model, charts: model.weeklyCharts) }
            }
            .padding(Spacing.medium)
        }
        .navigationTitle("Recent load")
        .navigationBarTitleDisplayModeInline()
    }
}

private struct WeeklyLoadCard: View {
    let load: WeeklyLoadReading

    private var tone: StatusTone {
        switch load.zone {
        case .below: .neutral
        case .usual: .positive
        case .above: .caution
        }
    }

    var body: some View {
        Card(tone: tone) {
            VStack(alignment: .leading, spacing: Spacing.small) {
                SectionHeader(Text("Load")) {
                    Text(load.value).font(.title3.weight(.heavy))
                }
                RangeGauge(
                    value: load.ratio, scale: WeeklyLoadScale.scale, usual: WeeklyLoadScale.usual,
                    tone: tone, accessibilityLabel: load.status
                )
                .accessibilityHidden(true)
                Text(load.status).font(.subheadline)
                Text(load.usualRange).font(.subheadline).foregroundStyle(.primary)
                ForEach(load.details, id: \.self) {
                    Text($0).font(.subheadline).foregroundStyle(.primary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct LoadCard: View {
    let row: RecentLoadRow

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text(row.title).font(.headline).accessibilityAddTraits(.isHeader)
                Text(row.value).font(.title3.weight(.heavy))
                if let comparison = row.comparison {
                    Text(comparison).font(.subheadline).foregroundStyle(.primary)
                }
                ForEach(row.details, id: \.self) {
                    Text($0).font(.subheadline).foregroundStyle(.primary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private extension View {
    func navigationBarTitleDisplayModeInline() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}

#Preview("Recovery & Progress") {
    NavigationStack {
        TrendsView(model: RecoveryProgressModel(sources: []))
    }
}
