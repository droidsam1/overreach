import DesignSystem
import SwiftUI
import TodayPresentation

/// A rating saves immediately, keeping the post-run answer to one tap.
struct RunEffortCard: View {
    let prompt: RunEffortPrompt
    let isSaving: Bool
    let saveFailed: Bool
    let answer: (Double?, String?, Bool, Bool) -> Void
    @State private var pendingAnswer: PendingAnswer?
    @State private var confirmsEasyProtocol = false
    @State private var conditionsComparable = false
    @State private var progressionComparable = false
    @State private var protocolName = ""

    var body: some View {
        Card(radius: Radius.tile) {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("How hard was your run?").font(.subheadline.weight(.semibold))
                Text(prompt.summary).font(.footnote).foregroundStyle(.secondary)
                Text("Rate the whole session: 0 is rest, 10 is your maximum effort.")
                    .font(.footnote).foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 48))], spacing: Spacing.small) {
                    ForEach(0...10, id: \.self) { rating in
                        Button {
                            submit(PendingAnswer(
                                rating: Double(rating), protocolName: confirmedProtocol,
                                conditionsComparable: conditionsComparable,
                                progressionComparable: progressionComparable
                            ))
                        } label: {
                            Text(verbatim: "\(rating)")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(Text("Run effort: \(rating) out of 10"))
                    }
                }
                Toggle("This was a repeat easy run, not intervals", isOn: $confirmsEasyProtocol)
                    .font(.footnote)
                if confirmsEasyProtocol {
                    TextField("Same easy route or treadmill", text: $protocolName)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityHint(Text("Use the same route, or name the same treadmill protocol."))
                    Toggle("Route, grade and weather were similar", isOn: $conditionsComparable)
                        .font(.footnote)
                    Toggle("I was not intentionally progressing this run", isOn: $progressionComparable)
                        .font(.footnote)
                }
                Button("Skip this run") {
                    submit(PendingAnswer(
                        rating: nil, protocolName: nil,
                        conditionsComparable: false, progressionComparable: false
                    ))
                }
                    .frame(minHeight: 44)
                if saveFailed {
                    InlineNotice(
                        Text("Couldn't save run effort. Your answer is still here."),
                        tone: .critical,
                        retry: retryAnswer
                    )
                }
            }
            .disabled(isSaving)
        }
    }

    private var confirmedProtocol: String? {
        guard confirmsEasyProtocol else { return nil }
        let value = protocolName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard conditionsComparable else { return nil }
        return value.isEmpty ? "Repeat easy route" : value
    }

    private func submit(_ pending: PendingAnswer) {
        pendingAnswer = pending
        answer(pending.rating, pending.protocolName, pending.conditionsComparable, pending.progressionComparable)
    }

    private func retryAnswer() {
        guard let pendingAnswer else { return }
        answer(
            pendingAnswer.rating, pendingAnswer.protocolName,
            pendingAnswer.conditionsComparable, pendingAnswer.progressionComparable
        )
    }
}

private struct PendingAnswer {
    let rating: Double?
    let protocolName: String?
    let conditionsComparable: Bool
    let progressionComparable: Bool
}
