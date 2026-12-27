import DesignSystem
import Domain
import DomainDisplay
import PlanPresentation
import PresentationKit
import SwiftUI

struct PlanWeekStrip: View {
    let days: [PlanWeekDay]
    let details: [WeekDayDetail]
    @State private var selectedDay: WeekDayDetail?

    init(days: [PlanWeekDay], details: [WeekDayDetail]) {
        self.days = days
        self.details = details
    }

    var body: some View {
        WeekStrip(days: days.map(Self.weekDay)) { index in
            if details.indices.contains(index) { selectedDay = details[index] }
        }
        .sheet(item: $selectedDay) { day in
            WeekDayDetailsView(title: day.title, rows: day.activities.map { "\($0.title) · \($0.state)" })
        }
    }

    private static func weekDay(_ day: PlanWeekDay) -> WeekDay {
        let kind = WeekDayKind(day.state, isToday: day.isToday)
        return WeekDay(
            id: day.id.hashValue, initial: day.initial, kind: kind, accessibilityLabel: day.accessibilityLabel,
            isToday: day.isToday,
            recordedActivitySymbols: day.recordedSports.map(\.symbolName),
            runBadge: day.runBadge.map(WeekRunBadgeKind.init)
        )
    }
}
