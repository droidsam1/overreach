import PresentationKit
import SwiftUI
import TodayPresentation

/// Today's check-in, opened from outside Today. It reads the stored answers first, so saving never replaces them
/// blindly.
public struct DailyCheckInSheet: View {
    private let load: @MainActor () async -> CheckInModel?
    private let onSaved: () -> Void
    @State private var model: CheckInModel?
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss

    public init(
        load: @escaping @MainActor () async -> CheckInModel?, onSaved: @escaping () -> Void = {}
    ) {
        self.load = load
        self.onSaved = onSaved
    }

    public var body: some View {
        Group {
            if let model {
                CheckInView(model: model, onSaved: onSaved)
            } else {
                NavigationStack {
                    VStack {
                        if failed {
                            Text(CheckInModel.unavailableMessage)
                        } else {
                            ProgressView()
                        }
                    }
                    .padding()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { dismiss() }
                        }
                    }
                }
            }
        }
        .task {
            guard model == nil else { return }
            model = await load()
            failed = model == nil
        }
    }
}
