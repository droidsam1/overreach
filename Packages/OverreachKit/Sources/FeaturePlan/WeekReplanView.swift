import DesignSystem
import PlanPresentation
import SwiftUI

struct WeekReplanView: View {
    let model: PlanModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                if let message = model.errorMessage {
                    InlineNotice(Text(verbatim: message), tone: .critical)
                }
                if let details = model.weekReplanDetails {
                    changes(details)
                } else if model.isAnalysing {
                    LoadingState("Analysing your history…")
                } else if model.canUndoWeekReplan {
                    Text("Week plan updated").font(.headline)
                } else {
                    Text("No week changes to review.").foregroundStyle(.secondary)
                }
                if model.canUndoWeekReplan {
                    Button("Undo week changes") { Task { await model.undoWeekReplan() } }
                        .buttonStyle(SecondaryButtonStyle())
                        .disabled(model.isSavingProfile)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.medium)
        }
        .navigationTitle("Review week changes")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func changes(_ details: WeekReplanDetails) -> some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            if details.isReadOnly {
                Text(verbatim: details.leadingReason).foregroundStyle(.secondary)
            }
            ForEach(Array(details.preview.explanations.enumerated()), id: \.offset) { _, line in
                Text(verbatim: line).foregroundStyle(.secondary)
            }
            ForEach(details.changes) { row in
                Card {
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        scheduleLine(label: Text("Before"), value: row.before)
                        scheduleLine(label: Text("After"), value: row.after)
                        ExplainedLines(lines: [row.reason])
                    }
                }
            }
            ForEach(Array(details.effortNotes.enumerated()), id: \.offset) { _, note in
                Text(verbatim: note).foregroundStyle(.secondary)
            }
            if !details.missed.isEmpty {
                Card {
                    VStack(alignment: .leading, spacing: Spacing.medium) {
                        SectionHeader(Text("Missed sessions to let go"))
                        ForEach(details.missed) { row in
                            VStack(alignment: .leading, spacing: Spacing.small) {
                                Text(verbatim: row.session).font(.headline)
                                ExplainedLines(lines: [row.reason])
                            }
                        }
                    }
                }
            }
            if let disclaimer = details.disclaimer {
                Text(verbatim: disclaimer).font(.footnote).foregroundStyle(.secondary)
            }
            if !details.isReadOnly {
                actions(details)
            }
        }
    }

    private func actions(_ details: WeekReplanDetails) -> some View {
        VStack(spacing: Spacing.small) {
            if details.requiresEasierChoice {
                Button("Apply easier option") { Task { await model.applyEasierWeekReplan(details) } }
                    .buttonStyle(PrimaryButtonStyle())
            } else {
                Button("Apply week changes") { Task { await model.applyWeekReplan(details) } }
                    .buttonStyle(PrimaryButtonStyle())
            }
            if details.requiresEasierChoice {
                Button("Leave session out") { Task { await model.declineWeekReplan(details) } }
                    .buttonStyle(SecondaryButtonStyle())
            } else {
                Button("Keep current plan") { Task { await model.declineWeekReplan(details) } }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .disabled(model.isSavingProfile)
    }

    private func scheduleLine(label: Text, value: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            label.font(.caption).foregroundStyle(.secondary)
            Text(verbatim: value).font(.headline)
        }
        .accessibilityElement(children: .combine)
    }
}
