import DesignSystem
import Domain
import SwiftUI
import TodayPresentation

/// A profile question asked in context (ADR-0041, rule 5): one tap answers it, "Later" brings it back tomorrow.
struct ProfileQuestionPrompt: View {
    let card: ProfileQuestionCard
    let stopRange: ClosedRange<Date>?
    let answer: (String, Date?) -> Void
    @State private var selectedAnswer: String?
    @State private var stopDate = Date()
    let later: () -> Void

    var body: some View {
        TodayPromptCard(title: Text(card.title), detail: Text(card.detail), dismiss: later) {
            VStack(alignment: .leading, spacing: Spacing.small) {
                ForEach(card.answers) { option in
                    Button(option.title) {
                        if stopRange != nil && option.id == CycleTrackingMode.naturalCycle.rawValue {
                            selectedAnswer = option.id
                        } else {
                            answer(option.id, nil)
                        }
                    }
                        .buttonStyle(SecondaryButtonStyle())
                }
                Button("Later", action: later)
                    .controlSize(.large)
            }
        }
        .sheet(isPresented: Binding(
            get: { selectedAnswer != nil }, set: { if !$0 { selectedAnswer = nil } }
        )) {
            if let range = stopRange, let selectedAnswer {
                NavigationStack {
                    Form {
                        DatePicker("When did your hormonal method stop?", selection: $stopDate,
                                   in: range, displayedComponents: .date)
                        Text("Use the last hormone pill, removal day, or the day the next injection was due.")
                    }
                    .navigationTitle("Hormonal contraception")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Skip") { answer(selectedAnswer, nil); self.selectedAnswer = nil }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") { answer(selectedAnswer, stopDate); self.selectedAnswer = nil }
                        }
                    }
                }
            }
        }
    }
}

