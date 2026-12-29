import SwiftUI

extension RootView {
    /// The tabs, routed by what happens outside them: a tapped reminder or a check-in saved from a report.
    var routedTabs: some View {
        tabs
            .onReceive(NotificationCenter.default.publisher(for: .openTodayFromReminder)) { _ in
                showsSettings = false
                selectedTab = .today
            }
            .onReceive(NotificationCenter.default.publisher(for: .checkInSavedOutsideToday)) { _ in
                Task { await todayModel.load() }
            }
    }
}
