import DesignSystem
import SwiftUI

extension TodayView {
    var weekReplanPrompt: some View {
        Group {
            if let reason = model.weekReplanReason, let onReviewWeekReplan {
                TodayPromptCard(
                    title: Text("Adjust this week?"), detail: Text(verbatim: reason),
                    dismiss: model.dismissPendingPrompt
                ) {
                    if let preview = model.weekReplanPreview {
                        ForEach(Array(preview.lines.enumerated()), id: \.offset) { _, line in
                            Text(verbatim: line).foregroundStyle(.secondary)
                        }
                    }
                    Button("Review changes", action: onReviewWeekReplan)
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
        }
    }
}
