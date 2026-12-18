import DesignSystem
import Domain
import PlanPresentation
import SwiftUI

struct RunningGoalProgressView: View {
    let model: PlanModel
    let onOpenToday: (() -> Void)?
    @State private var selected: RunningGoalResultRow?

    init(model: PlanModel, onOpenToday: (() -> Void)? = nil) {
        self.model = model
        self.onOpenToday = onOpenToday
    }

    var body: some View {
        ScrollView {
            if let progress = model.runningGoalProgress {
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    Card {
                        VStack(alignment: .leading, spacing: Spacing.small) {
                            Text(progress.goal).font(.title2.bold())
                            Text(progress.status).foregroundStyle(.secondary)
                            if let pathway = model.runningGoalPathway {
                                if let date = pathway.targetDate { Text(date) }
                                if let latest = pathway.latestResult { Text(latest) }
                                if let comparison = pathway.comparison { Text(comparison) }
                                Text(pathway.nextAction).font(.subheadline)
                                if !pathway.raceEvidence.isEmpty {
                                    DisclosureGroup("Race results used") {
                                        ForEach(pathway.raceEvidence.indices, id: \.self) { index in
                                            Text(pathway.raceEvidence[index])
                                        }
                                        Text("Race comparisons use whole elapsed times at the goal distance.")
                                    }
                                    .font(.footnote).foregroundStyle(.secondary)
                                } else if !pathway.linkedEvidence.isEmpty {
                                    DisclosureGroup("Linked runs used") {
                                        ForEach(pathway.linkedEvidence.indices, id: \.self) { index in
                                            Text(pathway.linkedEvidence[index])
                                        }
                                    }
                                    .font(.footnote).foregroundStyle(.secondary)
                                }
                                Text("Progress can vary from run to run.").font(.footnote).foregroundStyle(.secondary)
                                if pathway.offersTodayGuidance, let onOpenToday {
                                    Button("Open Today", action: onOpenToday)
                                        .frame(minHeight: 44)
                                }
                                NavigationLink("Open training calendar") {
                                    HybridCalendarView(model: model, initialDay: pathway.nextScheduledDay)
                                }
                                .frame(minHeight: 44)
                            }
                        }
                    }
                    if let intensity = model.runningIntensity {
                        RunningIntensityCards(
                            intensity: intensity,
                            mark: { candidate in Task { await model.markTimeTrial(candidate) } },
                            unmark: { Task { await model.clearTimeTrials() } }
                        )
                    }
                    if let line = model.runningEfficiencyLine {
                        SectionHeader(Text("Easy-run heart rate and pace"))
                        Card {
                            VStack(alignment: .leading, spacing: Spacing.small) {
                                ExplainedLines(lines: [line])
                                if let disclaimer = model.runningEfficiencyDisclaimer {
                                    Text(disclaimer).font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    SectionHeader(Text("Linked runs"))
                    if progress.rows.isEmpty {
                        Text("Link a recorded run in the running calendar to see it here.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(progress.rows) { row in
                        Button {
                            selected = row
                        } label: {
                            Card {
                                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                                    Text(row.date + " Â· " + row.summary).font(.headline)
                                    Text(row.painStatus).font(.subheadline).foregroundStyle(.secondary)
                                    if let continuity = row.continuityStatus {
                                        Text(continuity).font(.subheadline).foregroundStyle(.secondary)
                                    }
                                    if row.meetsGoal {
                                        Label("Meets your goal", systemImage: "checkmark.circle")
                                            .font(.footnote)
                                    }
                                }
                                .frame(minHeight: 44, alignment: .leading)
                                .accessibilityElement(children: .combine)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(Spacing.medium)
            }
        }
        .task(id: model.runningEfficiencyRuns) { await model.loadRunningEfficiency() }
        .navigationTitle("Running goal progress")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .sheet(item: $selected) { row in RunningPainView(model: model, row: row) }
    }
}

private struct RunningIntensityCards: View {
    let intensity: RunningIntensityNotice
    let mark: (TimeTrialOffer.Candidate) -> Void
    let unmark: () -> Void

    var body: some View {
        SectionHeader(Text("Training intensity"))
        card([intensity.basis] + intensity.targets + intensity.notes)
        if intensity.canUnmarkTimeTrial {
            Button("Not a time trial", action: unmark).frame(minHeight: 44)
        }
        if let offer = intensity.timeTrialOffer {
            SectionHeader(Text("12-minute time trial"))
            Card {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    ExplainedLines(lines: [offer.guide])
                    if offer.candidates.isEmpty {
                        Text(offer.noCandidatesText).font(.subheadline).foregroundStyle(.secondary)
                    }
                    ForEach(offer.candidates) { candidate in
                        Button { mark(candidate) } label: {
                            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                                Text(candidate.title).font(.subheadline)
                                Text("Mark as time trial").font(.footnote).foregroundStyle(.secondary)
                            }
                            .frame(minHeight: 44, alignment: .leading)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        if !intensity.findings.isEmpty {
            SectionHeader(Text("Planned runs to review"))
            card(intensity.findings)
        }
    }

    private func card(_ lines: [ExplainedLine]) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.small) {
                ExplainedLines(lines: lines)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct RunningPainView: View {
    let model: PlanModel
    let row: RunningGoalResultRow
    @State private var during: Int?
    @State private var after: Int?
    @State private var settled: Bool?
    @State private var continuous: Bool?
    @Environment(\.dismiss) private var dismiss

    init(model: PlanModel, row: RunningGoalResultRow) {
        self.model = model
        self.row = row
        let result = row.result
        _during = State(initialValue: result.severityDuring ?? result.painDuring.map { $0 ? nil : 0 } ?? nil)
        _after = State(initialValue: result.severityAfter ?? result.painAfter.map { $0 ? nil : 0 } ?? nil)
        _settled = State(initialValue: result.settledByMorning)
        _continuous = State(initialValue: result.declaredContinuous)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let message = model.errorMessage {
                    InlineNotice(Text(message), tone: .critical)
                }
                Section {
                    Picker("Pain during the run", selection: $during) { severityAnswers }
                    Picker("Pain after the run", selection: $after) { severityAnswers }
                    if (during ?? 0) > 0 || (after ?? 0) > 0 {
                        Picker("Gone by the next morning", selection: $settled) {
                            Text("Not sure").tag(nil as Bool?)
                            Text("No").tag(Optional(false))
                            Text("Yes").tag(Optional(true))
                        }
                    }
                } header: {
                    Text(row.date + " Â· " + row.summary)
                } footer: {
                    Text("0 is no pain and 10 is the worst you can imagine. Not medical advice.")
                }
                if row.asksContinuity {
                    Section {
                        Picker("Ran it all without walking", selection: $continuous) {
                            Text("Not sure").tag(nil as Bool?)
                            Text("No").tag(Optional(false))
                            Text("Yes").tag(Optional(true))
                        }
                    } footer: {
                        Text("This recording does not show walk breaks, so your answer is used.")
                    }
                }
            }
            .navigationTitle("Pain report")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            let saved = await model.saveRunningPain(
                                row, severityDuring: during, severityAfter: after, settledByMorning: settled,
                                declaredContinuous: continuous)
                            if saved { dismiss() }
                        }
                    }
                    .disabled(model.isSavingRunningPain)
                }
            }
        }
    }

    private var severityAnswers: some View {
        Group {
            Text("Not sure").tag(nil as Int?)
            ForEach(RunPainReport.scale, id: \.self) { Text(verbatim: "\($0)/10").tag(Optional($0)) }
        }
    }
}

#if DEBUG
#Preview("Race paces") { RunningIntensityPreview(scenario: .race) }
#Preview("Time trial paces") { RunningIntensityPreview(scenario: .timeTrial) }
#Preview("Training paces") { RunningIntensityPreview(scenario: .training) }
#Preview("No estimate") { RunningIntensityPreview(scenario: .noEstimate) }

private struct RunningIntensityPreview: View {
    let scenario: RunningIntensityNotice.PreviewScenario

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                RunningIntensityCards(intensity: .preview(scenario), mark: { _ in }, unmark: {})
            }
            .padding(Spacing.medium)
        }
    }
}
#endif
