import DesignSystem
import Domain
import SwiftUI
import TrendsPresentation

/// The questions about long cycles, one card each.
struct CycleMissedLogCards: View {
    let model: CycleModel
    let questions: [CycleModel.MissedLogQuestion]

    var body: some View {
        if let error = model.answerError { InlineNotice(Text(error), tone: .critical) }
        ForEach(questions) { question in
            Card {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    Text(question.text).font(.subheadline)
                    Button("Yes, I missed one") { answer(.missedLog, question) }
                        .buttonStyle(SecondaryButtonStyle())
                    Button("No, it was one cycle") { answer(.realCycle, question) }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
        }
    }

    private func answer(_ answer: LongCycleAnswer, _ question: CycleModel.MissedLogQuestion) {
        Task { await model.answer(answer, to: question) }
    }
}

/// Heat, race and iron notes. Plain text: none of them is a warning.
struct CyclePracticalNotesCard: View {
    let notes: [CycleModel.Note]

    var body: some View {
        if !notes.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    Text("Worth knowing").font(.headline).accessibilityAddTraits(.isHeader)
                    ForEach(notes, id: \.text) { note in
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            Text(note.text).font(.subheadline)
                            Text(note.evidence).font(.footnote).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
