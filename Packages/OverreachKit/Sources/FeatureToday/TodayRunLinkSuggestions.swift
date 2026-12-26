import DesignSystem
import SwiftUI
import TodayPresentation

struct TodayRunLinkSuggestions: View {
    let model: TodayModel
    @State private var saving = false
    @State private var saveFailed = false

    var body: some View {
        if !model.runLinkSuggestions.isEmpty {
            DisclosureGroup("Link a recorded run to your plan") {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    ForEach(model.runLinkSuggestions) { suggestion in
                        Button {
                            saving = true
                            saveFailed = false
                            Task {
                                saveFailed = !(await model.confirmRunLink(suggestion))
                                saving = false
                            }
                        } label: {
                            VStack(alignment: .leading) {
                                Text(verbatim: suggestion.activity)
                                Text(verbatim: suggestion.session).font(.caption)
                            }
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                    if saveFailed { Text("Could not link this run. Try again.").font(.caption) }
                }
            }
            .disabled(saving)
        }
    }
}
