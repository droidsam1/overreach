import SwiftUI

/// A scalable icon button for the active workout's finish action.
struct FinishWorkoutButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "checkmark")
                .font(.headline)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Finish")
        .accessibilityIdentifier("workout.finish")
    }
}
