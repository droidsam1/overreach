import Foundation
import PresentationKit
import SwiftUI
import TrendsPresentation

public struct LiftProgressSettingsRoute: Hashable {
    public let exerciseID: UUID
}

struct LiftProgressGuidance: View {
    let lift: StrengthPerformanceOption
    let series: [PerformanceSeries]
    let format: Format

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(lift.progressionStatus).font(.subheadline)
            if let estimate = series.first(where: { $0.resultKind == .estimated }),
               let explanation = estimate.trendAccessibilitySummary, let trend = estimate.trend {
                DisclosureGroup {
                    Text(explanation).font(.footnote).foregroundStyle(.secondary)
                } label: {
                    Text(trend).font(.subheadline)
                }
            } else {
                Text("Trends need comparable sets with effort ratings logged in Overreach on a supported lift.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if let target = lift.baselinePrescription(format: format) {
                Text(target).font(.subheadline)
                Text("The baseline uses the last logged routine when available.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text("The workout can adjust this prescription for the selected routine, training plan, or recovery.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if let evidence = lift.targetEvidence {
                    Text(evidence).font(.footnote).foregroundStyle(.secondary)
                }
                NavigationLink(value: LiftProgressSettingsRoute(exerciseID: lift.exerciseID)) {
                    Text("Progression settings")
                }
                .font(.subheadline)
            }
        }
    }
}
