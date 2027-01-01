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
