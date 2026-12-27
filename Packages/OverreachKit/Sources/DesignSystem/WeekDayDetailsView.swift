import SwiftUI

/// A scrollable, text-based view of a selected day's activities.
public struct WeekDayDetailsView: View {
    private let title: String
    private let rows: [String]
    @Environment(\.dismiss) private var dismiss

    public init(title: String, rows: [String]) {
        self.title = title
        self.rows = rows
    }

    public var body: some View {
        NavigationStack {
            List {
                if rows.isEmpty {
                    Text("No activities on this day.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        Text(verbatim: row)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
