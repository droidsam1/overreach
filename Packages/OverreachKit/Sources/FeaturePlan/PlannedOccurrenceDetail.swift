import DesignSystem
import SwiftUI

/// Read-only details for a scheduled workout occurrence, shared by Plan and Today routes.
public struct PlannedOccurrenceDetail: View {
    private let title: String
    private let date: String
    private let detail: String?

    public init(title: String, date: String, detail: String? = nil) {
        self.title = title
        self.date = date
        self.detail = detail
    }

    public var body: some View {
        Form {
            Section("Scheduled workout") {
                Label(title, systemImage: "calendar")
                Label(date, systemImage: "calendar.day.timeline.left")
                if let detail {
                    Text(verbatim: detail).foregroundStyle(.secondary)
                }
            }
            Section {
                Text("This is a planned workout. It has not been started.")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Workout details")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
