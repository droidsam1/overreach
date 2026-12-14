import DesignSystem
import PlanPresentation
import SwiftUI
import TrendsPresentation

/// Progress in "Recovery & Progress": the last recovery periods, lifts that stopped progressing and the linked
/// running results. Shown from the Recovery tab, from Plan's "View progress" and from Today's deload explanation.
public struct PlanProgressView: View {
    private let model: PlanModel
    private let performance: RecoveryProgressModel?
    private let onOpenStrengthSession: (UUID) -> Void

    public init(
        model: PlanModel, performance: RecoveryProgressModel? = nil,
        onOpenStrengthSession: @escaping (UUID) -> Void = { _ in }
    ) {
        self.model = model
        self.performance = performance
        self.onOpenStrengthSession = onOpenStrengthSession
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                summary
                if let message = model.errorMessage {
                    InlineNotice(Text(message), tone: .critical) { Task { await model.load() } }
                }
                if model.isAnalysing {
                    LoadingState("Loading…")
                } else if !model.hasProgress {
                    Text("No progress yet. Log workouts or link runs to see recovery, stalled lifts and goal results.")
                        .foregroundStyle(.secondary)
                }
                if model.runningGoalProgress == nil, model.liftsToUnblockRows.isEmpty,
                   model.importedPlanProgress.isEmpty, model.skillGoalRows.isEmpty, model.hasProgress {
                    Card {
                        Text("Your sessions are building a baseline. Log another comparable session to see change.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                if !model.importedPlanProgress.isEmpty {
                    Card {
                        VStack(alignment: .leading, spacing: Spacing.small) {
                            SectionHeader(Text("Strength plan"))
                            ForEach(model.importedPlanProgress) { block in
                                DisclosureGroup {
                                    ForEach(block.weeks) { week in
                                        AdaptiveStack(verticalAlignment: .firstTextBaseline, spacing: Spacing.xSmall) {
                                            Text(week.title)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                            Text(week.summary).foregroundStyle(.secondary)
                                        }
                                        .accessibilityElement(children: .combine)
                                    }
                                } label: {
                                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                                        Text(block.title).font(.headline)
                                        Text(block.summary).foregroundStyle(.secondary)
                                        if let fraction = block.fraction {
                                            ProgressBar(
                                                segments: [.init(fraction: fraction, color: ActivityPalette.strength)],
                                                accessibilityLabel: block.summary, accessibilityValue: ""
                                            )
                                            .accessibilityHidden(true)
                                        }
                                    }
                                    .accessibilityElement(children: .combine)
                                }
                            }
                        }
                    }
                }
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
                if model.hasRecoveryHistory {
                    DisclosureGroup("Recovery periods") {
                        VStack(alignment: .leading, spacing: Spacing.small) {
                            RecoveryHistoryRows(model: model, showsDeloadHistory: true)
                        }
                        .padding(.top, Spacing.small)
                    }
                    .padding(Spacing.medium)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
                if !model.liftsToUnblockRows.isEmpty {
                    DisclosureGroup("Strength changes") {
                        LiftsToUnblockSection(model: model).padding(.top, Spacing.small)
                    }
                    .padding(Spacing.medium)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
                if let progress = model.runningGoalProgress {
                    NavigationLink {
                        RunningGoalProgressView(model: model)
                    } label: {
                        Card {
                            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                                SectionHeader(Text("Running goal"))
                                Text(progress.goal).font(.headline)
                                Text(progress.status).font(.subheadline).foregroundStyle(.secondary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .buttonStyle(.plain)
                }
                if let performance, performance.showsPerformance {
                    NavigationLink {
                        PerformanceProgressView(
                            model: performance, onOpenStrengthSession: onOpenStrengthSession, plan: EmptyView()
                        )
                    } label: {
                        NavigationCardRow(
                            title: "Strength and running results", symbolName: "chart.line.uptrend.xyaxis",
                            detail: performance.progressSummary
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(Spacing.medium)
        }
        .navigationTitle("Progress")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await model.load() }
        .refreshable { await model.load() }
    }

    @ViewBuilder private var summary: some View {
        if model.hasProgress {
            ProgressLeadCard(summary: model.progressSummary)
        }
    }
}

private struct ProgressLeadCard: View {
    let summary: String

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text("Your progress").font(.headline)
                Text(summary).font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

struct RecoveryHistoryRows: View {
    let model: PlanModel
    @State var showsDeloadHistory = false

    var body: some View {
        if let summary = model.lastDeloadSummary {
            Text(summary)
        }
        if !model.deloadRows.isEmpty {
            DisclosureGroup("Deloads and rest periods", isExpanded: $showsDeloadHistory) {
                ForEach(model.deloadRows) { row in
                    deloadDetails(row)
                }
            }
        }
        ForEach(model.pendingDeloadRows) { row in
            deloadQuestion(row)
        }
        if !model.olderDeloadRows.isEmpty {
            DisclosureGroup("Older periods") {
                ForEach(model.olderDeloadRows) { row in
                    deloadQuestion(row)
                }
            }
        }
    }

    private func deloadQuestion(_ row: DeloadQuestionRow) -> some View {
        DeloadQuestionView(model: model, row: row)
    }

    private func deloadDetails(_ row: DeloadRow) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            Text(row.start...row.end)
            Text(row.reason.text).foregroundStyle(.secondary)
            Text(row.reason.evidence).font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// "Was this a rest period?" with its details and the two answers. Shown in Plan beside the block decision it
/// affects and in Progress with the other recovery periods.
struct DeloadQuestionView: View {
    let model: PlanModel
    let row: DeloadQuestionRow

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text("Was this a rest period?").font(.headline)
            Text(row.details.dates)
            if let strength = row.details.strength { Text(strength) }
            if let running = row.details.running { Text(running) }
            Text(row.details.reason).font(.footnote).foregroundStyle(.secondary)
            Button("Yes, it was rest") {
                Task { await model.reviewDeload(id: row.id, accepted: true) }
            }
            Button("No") {
                Task { await model.reviewDeload(id: row.id, accepted: false) }
            }
        }
        .buttonStyle(.borderless)
        .disabled(model.isReviewingDeload)
    }
}

#Preview("Progress summary · Light") {
    ProgressLeadCard(summary: "Squat: Median change +5 kg · 4 current sessions · 3 previous")
        .padding()
        .preferredColorScheme(.light)
}

#Preview("Progress summary · Dark · Large text") {
    ProgressLeadCard(summary: "Running goal: building toward your planned distance")
        .padding()
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility3)
}
