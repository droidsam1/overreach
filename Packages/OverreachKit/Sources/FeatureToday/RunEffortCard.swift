import DesignSystem
import SwiftUI
import TodayPresentation

/// A rating saves immediately, keeping the post-run answer to one tap.
struct RunEffortCard: View {
    let prompt: RunEffortPrompt
    let isSaving: Bool
    let saveFailed: Bool
    let answer: (Double?, String?, Bool, Bool) -> Void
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
                            answer(Double(rating), confirmedProtocol, conditionsComparable, progressionComparable)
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
                Button("Skip this run") { answer(nil, nil, false, false) }
                    .frame(minHeight: 44)
                if saveFailed {
                    Text("Couldn't save run effort. Tap your answer to try again.")
                        .font(.footnote).foregroundStyle(.red)
                        .accessibilityAddTraits(.updatesFrequently)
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
}
