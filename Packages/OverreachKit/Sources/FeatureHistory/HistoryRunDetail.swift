import DesignSystem
import HistoryPresentation
import PresentationKit
import SwiftUI

struct HistoryRunRow: View {
    let run: HistoryRunActivity
    var showsDate = true

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
            Image(systemName: Symbols.run)
                .foregroundStyle(ActivityPalette.run)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text(run.title).font(.headline)
                if showsDate {
                    Text(run.startedAt, format: .dateTime.day().month().year())
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.small) { metrics }
                    VStack(alignment: .leading, spacing: Spacing.xSmall) { metrics }
                }
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.primary)
                Text(run.sourceText)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var metrics: some View {
        Text(run.distance)
        Text(run.duration)
        if let pace = run.pace {
            Text(pace)
        }
    }
}

public struct HistoryRunDetail: View {
    @Environment(\.dismiss) private var dismiss
    @State private var weather: [HistoryMetric] = []
    @State private var attribution = ""
    @State private var attributionURL: URL?
    let run: HistoryRunActivity
    let history: HistoryModel

    public init(run: HistoryRunActivity, history: HistoryModel) {
        self.run = run
        self.history = history
    }

    public var body: some View {
        List {
            SessionDetailHeader(
                activity: .run, title: run.title, date: run.startedAt,
                metrics: [
                    SummaryMetric(label: L10n.text("Distance"), value: run.distance),
                    SummaryMetric(label: L10n.text("Duration"), value: run.duration),
                    run.pace.map { SummaryMetric(label: L10n.text("Pace"), value: $0) }
                ].compactMap { $0 }
            )
            Section {
                if let heartRate = run.heartRate {
                    LabeledContent("Average heart rate", value: heartRate)
                }
                ForEach(run.trainingMetrics) { metric in
                    LabeledContent(metric.label, value: metric.value)
                }
            }
            if !weather.isEmpty {
                Section {
                    ForEach(weather) { metric in
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            Text(metric.label).font(.subheadline).foregroundStyle(.primary)
                            Text(metric.value).font(.subheadline).foregroundStyle(.primary)
                        }
                    }
                } header: {
                    Text("Estimated weather near the start")
                } footer: {
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text("Conditions are estimated for the approximate area and time of this run.")
                        if let attributionURL {
                            Link(destination: attributionURL) {
                                Label(attribution, systemImage: "cloud.sun.fill")
                            }
                        } else {
                            Text(verbatim: attribution)
                        }
                    }
                }
            }
            if !run.movementMetrics.isEmpty {
                Section("Running and walking") {
                    ForEach(run.movementMetrics) { metric in
                        LabeledContent(metric.label, value: metric.value)
                    }
                }
            }
            if let companion = history.runCompanion(for: run) {
                Section {
                    Menu {
                        Button("Yes") { history.answerRun(run, withDog: true) }
                        Button("No") { history.answerRun(run, withDog: false) }
                    } label: {
                        LabeledContent {
                            if let answer = companion.answer { Text(answer) }
                        } label: {
                            Label(companion.question, systemImage: "dog")
                        }
                        .frame(minHeight: 44)
                    }
                }
            }
            Section {
                if let match = run.match {
                    Button("Undo run link") {
                        history.chooseRunMatch(.separate, for: match)
                        dismiss()
                    }
                }
                LabeledContent("Sources", value: run.sourceText)
            }
        }
        .navigationTitle(run.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task(id: run.id) {
            let details = await history.weatherDetails(for: run)
            let credit = await history.weatherAttribution()
            let creditURL = await history.weatherAttributionURL()
            if !Task.isCancelled {
                weather = details
                attribution = credit
                attributionURL = creditURL
            }
        }
    }
}
