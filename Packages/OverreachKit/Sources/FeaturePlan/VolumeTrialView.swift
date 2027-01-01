import DesignSystem
import Domain
import PresentationKit
import PlanPresentation
import SwiftUI

struct VolumeTrialView: View {
    @State var model: VolumeTrialModel

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                Text("Choose one exercise and one working set to change in the next full weeks.")
                Picker("Routine", selection: $model.routineID) {
                    Text("Select a routine").tag(nil as UUID?)
                    ForEach(model.candidates) { item in Text(item.name).tag(Optional(item.id)) }
                }
                Picker("Exercise", selection: $model.exerciseID) {
                    Text("Select an exercise").tag(nil as UUID?)
                    ForEach(model.exerciseOptions, id: \.value) { item in
                        Text(item.name).tag(Optional(item.value))
                    }
                }
                .id(model.routineID)
                .onChange(of: model.routineID) { _, _ in model.exerciseID = nil }
                Picker("Working sets", selection: $model.delta) {
                    Text("Remove one set").tag(-1)
                    Text("Add one set").tag(1)
                }
                Picker("Duration in weeks", selection: $model.duration) {
                    ForEach(1...4, id: \.self) { Text(String($0)).tag($0) }
                }
                Button("Preview change") { model.makePreview() }
                    .disabled(model.exerciseID == nil || model.busy)
            }
            if let preview = model.preview {
                Section("Review change") {
                    Text(L10n.format("Ends on {1}", preview.end.description))
                    ForEach(preview.weeks, id: \.number) { week in
                        Text(L10n.format("Week {1}", week.number))
                        ForEach(model.lines(for: week), id: \.self) { line in
                            Text(line)
                        }
                    }
                    Button("Confirm change") { Task { await model.confirm() } }
                        .disabled(model.busy)
                    Button("Cancel") { dismissPreview() }.disabled(model.busy)
                }
            }
            if model.canUndo {
                Section {
                    Button("Undo temporary set change") { Task { await model.undo() } }
                        .disabled(model.busy)
                }
            }
            if let message = model.message { Text(message) }
        }
        .disabled(model.busy)
        .navigationTitle("Try a volume change")
        .task { await model.load() }
    }

    private func dismissPreview() { model.cancelPreview() }
}
