import DesignSystem
import Domain
import PresentationKit
import SwiftUI
import TodayPresentation

/// Optional feedback in a detail sheet; no training prescription is changed by an answer.
struct DeloadFollowUpView: View {
    let card: DeloadFollowUpCard
    let model: TodayModel
    let reviewRecovery: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var saving = false
    @State private var saveFailed = false
    @State private var recorded: DeloadFollowUp.Answer?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    Text(verbatim: card.period).font(.subheadline)
                    Text(verbatim: card.summary).font(.headline)
                    ForEach(Array(card.details.enumerated()), id: \.offset) { row in
                        Text(verbatim: row.element)
                    }
                    Text(verbatim: card.rationale)
                    Text(verbatim: card.evidence).font(.caption)
                    Text(verbatim: HealthAdviceText.disclaimer).font(.caption)
                    if recorded == .stillUnusuallyTired {
                        Text("Answer saved. Review your recovery and symptoms before deciding how to return.")
                        Button("Review recovery") {
                            dismiss()
                            reviewRecovery()
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    } else {
                        Text("How do you feel before your next strength session?").font(.headline)
                        ForEach(DeloadFollowUp.Answer.allCases, id: \.self) { answer in
                            Button {
                                save(answer)
                            } label: {
                                Text(verbatim: DeloadFollowUpCard.title(answer))
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(SecondaryButtonStyle())
                            .disabled(saving)
                        }
                    }
                    if saveFailed { Text("Could not save your answer. Try again.").foregroundStyle(.secondary) }
                }
                .padding()
            }
            .navigationTitle(Text("After your planned easier week"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .interactiveDismissDisabled(saving)
        }
    }

    private func save(_ answer: DeloadFollowUp.Answer) {
        guard !saving else { return }
        saving = true
        saveFailed = false
        Task {
            let saved = await model.answerDeloadFollowUp(card, answer: answer)
            saving = false
            saveFailed = !saved
            if saved {
                recorded = answer
                if answer != .stillUnusuallyTired { dismiss() }
            }
        }
    }
}
