import SwiftUI

/// Marks a set whose range differs from the athlete's usual execution.
public struct ExecutionStandardOption: View {
    @Binding private var isChanged: Bool

    public init(isChanged: Binding<Bool>) {
        _isChanged = isChanged
    }

    public var body: some View {
        Toggle(isOn: $isChanged) {
            Text("Different range of motion")
        }
        Text("This set stays in your log and volume, but won't guide weight progression.")
    }
}
