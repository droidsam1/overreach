import SwiftUI

/// Marks a set whose range differs from the athlete's usual execution.
public struct ExecutionStandardOption: View {
    @Binding private var isChanged: Bool

    public init(isChanged: Binding<Bool>) {
        _isChanged = isChanged
    }

    public static func accessibilityState(isChanged: Bool) -> Text {
        isChanged ? Text("Different range of motion") : Text("Usual range of motion")
    }

    public var body: some View {
        Toggle(isOn: $isChanged) {
            Text("Different range of motion")
        }
        .accessibilityValue(Self.accessibilityState(isChanged: isChanged))
    }
}

/// Shown beside a marked set so its effect remains visible after closing the menu.
public struct ExecutionStandardExplanation: View {
    public init() {}

    public var body: some View {
        Text("This set stays in your log and volume, but won't guide weight progression.")
            .font(.footnote)
            .foregroundStyle(.secondary)
    }
}
