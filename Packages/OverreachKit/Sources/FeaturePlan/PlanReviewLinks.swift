import DesignSystem
import PlanPresentation
import SwiftUI

struct PlanReviewLinks: View {
    let model: PlanModel

    @ViewBuilder var body: some View {
        if model.hasFinishedVolumeTrial {
            NavigationLink { VolumeTrialReviewView(model: model.volumeTrialReviewModel(),
                                                         nextTrial: model.currentBlock?.isDeclared == true
                                                             ? model.volumeTrialModel() : nil) } label: {
                NavigationCardRow(title: "Review volume trial", symbolName: "chart.bar.xaxis")
            }
            .buttonStyle(.plain)
        }
        if model.currentBlock?.isDeclared == true, let trial = model.volumeTrialModel() {
            NavigationLink { VolumeTrialView(model: trial) } label: {
                Text("Try a volume change")
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        if let details = model.weekReplanDetails {
            NavigationLink {
                WeekReplanView(model: model)
            } label: {
                NavigationCardRow(title: "Review week changes", symbolName: "calendar", detail: details.leadingReason)
            }
            .buttonStyle(.plain)
        } else if model.canUndoWeekReplan {
            NavigationLink {
                WeekReplanView(model: model)
            } label: {
                NavigationCardRow(title: "Week plan updated", symbolName: "calendar")
            }
            .buttonStyle(.plain)
        }
    }
}
