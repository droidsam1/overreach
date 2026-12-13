import DesignSystem
import Domain
import PlanPresentation
import PresentationKit
import SwiftUI

struct MaintenanceView: View {
    @State var model: MaintenanceModel

    var body: some View {
        Form {
            Section {
                Text(model.introduction)
                Picker("Maintenance priority", selection: $model.priority) {
                    Text("Running priority").tag(StrengthMaintenancePriority.running)
                    Text("Busy schedule").tag(StrengthMaintenancePriority.busySchedule)
                    Text("Strength retention").tag(StrengthMaintenancePriority.strengthRetention)
                }
                DatePicker("Start", selection: $model.start, displayedComponents: .date)
                DatePicker("End", selection: $model.end, displayedComponents: .date)
                DatePicker("Review dose", selection: $model.review, displayedComponents: .date)
                Text(model.dateAdvice)
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Before and after") {
                Text(model.doseAdvice)
                Button("Use half-set example") { model.useHalfExample() }
                Button("Reset exercise scope") { model.resetScope() }
                if model.rows.isEmpty {
                    Text(model.missingPlanAdvice)
                }
                ForEach(model.rows) { row in
                    VStack(alignment: .leading) {
                        Text(row.title).font(.headline)
                        Text(L10n.format("Working sets: {1} → {2}", "\(row.before)", "\(row.after)"))
                        Stepper("Working sets", value: Binding(
                            get: { row.after }, set: { model.setSets($0, at: row.id) }
                        ), in: 1...max(1, row.before))
                        Button("Exclude from maintenance") { model.exclude(at: row.id) }
                            .frame(minHeight: 44)
                    }
                }
                Text(model.projection)
                Text(model.loadingAdvice)
                    .font(.footnote)
                Text(model.unknownAdvice)
                    .font(.footnote)
                Text(HealthAdviceText.disclaimer).font(.footnote).foregroundStyle(.secondary)
            }
            Section {
                if let error = model.errorMessage {
                    InlineNotice(Text(verbatim: error), tone: .critical) {
                        Task { await model.retryFailedOperation() }
                    }
                }
                if model.didSave { Label("Maintenance plan saved", systemImage: "checkmark") }
                Button("Confirm maintenance dose") { Task { await model.confirm() } }
                    .disabled(!model.canConfirm)
                if model.hasIntent {
                    Button("End maintenance intent") { Task { await model.finish() } }
                        .disabled(model.isSaving)
                }
                if model.canUndo {
                    Button("Undo maintenance change") { Task { await model.undo() } }
                        .disabled(model.isSaving)
                }
            }
        }
        .navigationTitle("Strength maintenance")
        .task { await model.load() }
        .disabled(model.isSaving)
    }
}
