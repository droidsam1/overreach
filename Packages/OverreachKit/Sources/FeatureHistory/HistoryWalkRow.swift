import DesignSystem
import HistoryPresentation
import PresentationKit
import SwiftUI

struct HistoryWalkRow: View {
    let walk: HistoryWalk
    let companion: HistoryWalkCompanion?
    let answer: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            NavigationLink {
                detail
            } label: {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Label(walk.title, systemImage: Symbols.walk).font(.headline)
                    Text(walk.detail).font(.subheadline).foregroundStyle(.secondary)
                    Text(walk.sourceText).font(.caption).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            if let companion {
                companionControl(companion)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("\(companion.question) \(walk.detail)")
            }
        }
    }

    private var detail: some View {
        List {
            SessionDetailHeader(
                activity: .walk, title: walk.title, date: walk.startedAt,
                metrics: [
                    SummaryMetric(
                        label: L10n.text("Duration"),
                        value: Duration.seconds(walk.durationSeconds)
                            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))
                    ),
                    walk.distance.map { SummaryMetric(label: L10n.text("Distance"), value: $0) }
                ].compactMap { $0 }
            )
            LabeledContent("Sources", value: walk.sourceText)
        }
        .navigationTitle(walk.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    @ViewBuilder
    private func companionControl(_ companion: HistoryWalkCompanion) -> some View {
        if companion.showsSuggestion {
            Text(companion.question)
            HStack {
                answers
            }
            .buttonStyle(SecondaryButtonStyle())
        } else {
            Menu {
                answers
            } label: {
                LabeledContent {
                    if let answer = companion.answer { Text(answer) }
                } label: {
                    Label(companion.question, systemImage: "dog")
                }
                .frame(minHeight: 44)
            }
            .buttonStyle(.borderless)
        }
    }

    private var answers: some View {
        Group {
            Button("Yes") { answer(true) }
            Button("No") { answer(false) }
        }
    }
}
