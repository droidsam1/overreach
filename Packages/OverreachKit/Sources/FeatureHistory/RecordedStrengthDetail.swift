import DesignSystem
import HistoryPresentation
import PresentationKit
import SwiftUI

struct RecordedStrengthRow: View {
    let recording: HistoryStrengthActivity

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
            Image(systemName: Symbols.strength)
                .foregroundStyle(ActivityPalette.strength)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text(recording.title).font(.headline)
                Text(recording.startedAt, format: .dateTime.day().month().year())
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                Text(recording.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct RecordedStrengthDetail: View {
    let recording: HistoryStrengthActivity
    let model: HistoryModel
    @State private var editor: SessionEditorModel?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            SessionDetailHeader(
                activity: .strength, title: recording.title, date: recording.startedAt,
                metrics: [
                    SummaryMetric(
                        label: L10n.text("Duration"),
                        value: Duration.seconds(recording.durationSeconds)
                            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
                    )
                ]
            )
            Section {
                Button("Log this workout", systemImage: "plus.circle.fill") {
                    editor = model.makeEditor(forRecording: recording.recordingID)
                }
            } footer: {
                Text("Log it with its exercises and sets. The watch's heart rate and load are added to it.")
            }
            RecordedStrengthMetrics(recording: recording)
            Section {
                Text(recording.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }
        }
        .navigationTitle(recording.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .sheet(item: $editor) { editor in
            SessionEditorView(model: editor) { saved in
                model.didSave(saved, fromRecording: recording.recordingID)
                dismiss()
            }
        }
    }
}

struct RecordedStrengthMetrics: View {
    let recording: HistoryStrengthActivity

    var body: some View {
        if !recording.metrics.isEmpty {
            Section(recording.source) {
                ForEach(recording.metrics) { metric in
                    LabeledContent(metric.label, value: metric.value)
                }
            }
        }
    }
}
