import DesignSystem
import SwiftUI
import WorkoutPresentation

struct NextSetAdjustmentRow: View {
    let adjustment: NextSetAdjustment
    let apply: () -> Void
    let applyMatching: () -> Void
    let keep: () -> Void
    let undo: () -> Void
    /// Reports the display, so the exposure can be recorded (ADR-0073).
    let onShow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            Text(adjustment.title).font(.subheadline.weight(.semibold))
            if let detail = adjustment.detail {
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            AdaptiveStack {
                if adjustment.isApplied {
                    Button("Undo", action: undo).frame(minHeight: 44)
                } else {
                    if adjustment.canApply {
                        Button("Apply", action: apply).frame(minHeight: 44)
                    }
                    Button("Keep target", action: keep).frame(minHeight: 44)
                }
            }
            .buttonStyle(.borderless)
            if adjustment.canApplyToMatchingSets {
                Button("Apply to matching pending sets", action: applyMatching)
                    .frame(minHeight: 44)
                    .buttonStyle(.borderless)
            }
        }
        .onChange(of: adjustment, initial: true) { onShow() }
    }
}
