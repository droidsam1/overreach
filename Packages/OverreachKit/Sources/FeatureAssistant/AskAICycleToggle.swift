import AssistantPresentation
import SwiftUI

/// The cycle opt-in of Ask AI, off by default, with what it shares and what it never does.
struct AskAICycleToggle: View {
    let model: AskAIModel
    let onChange: () -> Void

    var body: some View {
        Toggle(isOn: Binding(
            get: { model.includesCycle },
            set: {
                model.setIncludesCycle($0)
                onChange()
            }
        )) {
            Text("Include cycle data")
            Text("Setting, cycle day, estimated phase, regularity and symptoms. No fertile days or LH tests.")
        }
    }
}
