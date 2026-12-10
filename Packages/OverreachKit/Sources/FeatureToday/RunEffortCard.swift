import DesignSystem
import SwiftUI
import TodayPresentation

/// A rating saves immediately, keeping the post-run answer to one tap.
struct RunEffortCard: View {
    let prompt: RunEffortPrompt
    let isSaving: Bool
    let saveFailed: Bool
    let answer: (Double?) -> Void

    var body: some View {
        Card(radius: Radius.tile) {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("How hard was your run?").font(.subheadline.weight(.semibold))
                Text(prompt.summary).font(.footnote).foregroundStyle(.secondary)
                Text("Rate the whole session: 0 is rest, 10 is your maximum effort.")
                    .font(.footnote).foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 48))], spacing: Spacing.small) {
                    ForEach(0...10, id: \.self) { rating in
                        Button { answer(Double(rating)) } label: {
                            Text(verbatim: "\(rating)")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(Text("Run effort: \(rating) out of 10"))
                    }
                }
                Button("Skip this run") { answer(nil) }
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
}
