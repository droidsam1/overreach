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
                Text("Insufficient evidence for a trend").font(.subheadline)
            }
            if let target = lift.nextSessionGuidance(format: format) {
                Text(target).font(.subheadline)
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
