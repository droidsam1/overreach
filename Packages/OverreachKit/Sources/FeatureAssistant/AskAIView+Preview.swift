import AssistantPresentation
import SwiftUI

extension AskAIView {
    var reportPreview: some View {
        NavigationStack {
            ScrollView {
                if let preview = model.previewMessage {
                    Text(preview)
                        .font(.footnote.monospaced())
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
            }
            .navigationTitle("Preview report")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showsPreview = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Confirm report") {
                        model.confirmPreview()
                        showsPreview = false
                    }
                    .disabled(model.previewMessage == nil)
                }
            }
        }
    }
}
