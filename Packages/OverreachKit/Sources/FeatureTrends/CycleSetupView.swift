import DesignSystem
import Domain
import SwiftUI
import TrendsPresentation

/// Shown on the cycle screen until there is something recorded.
struct CycleFirstUseCard: View {
    let onStart: () -> Void

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Start your cycle log").font(.headline).accessibilityAddTraits(.isHeader)
                Text("Add when your last period started and your current situation.").font(.subheadline)
                Button("Set up", action: onStart)
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
    }
}

struct CycleSetupView: View {
    @State private var model: CycleSetupModel
    @Environment(\.dismiss) private var dismiss
    private let onSaved: () -> Void

    init(model: CycleSetupModel, onSaved: @escaping () -> Void) {
        _model = State(initialValue: model)
        self.onSaved = onSaved
    }

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                if let message = model.errorMessage {
                    Section {
                        Text(message).foregroundStyle(.primary)
                        if !model.isLoaded { Button("Try again") { Task { await model.load() } } }
                    }
                }
                Section {
                    Picker("Your situation", selection: $model.mode) {
                        ForEach(model.modeOptions) { option in
                            Text(option.name).tag(option.value)
                        }
                    }
                    if model.asksAboutLastPeriod {
                        Picker("Was your last period more than 12 months ago?", selection: $model.noPeriodForAYear) {
                            Text("Not provided").tag(Bool?.none)
                            Text("Yes").tag(Bool?.some(true))
                            Text("No").tag(Bool?.some(false))
                        }
                    }
                }
                if model.mode == .naturalCycle && model.asksContraceptionStop {
                    Section {
                        Toggle("I know when I stopped hormonal contraception", isOn: $model.knowsContraceptionStop)
                        if model.knowsContraceptionStop {
                            DatePicker("If you stopped a hormonal method, when?", selection: $model.contraceptionStop,
                                       in: model.stopDateRange, displayedComponents: .date)
                        }
                        Text(
                            "Use the last active pill, removal day or next injection due day. Skip future dates."
                        )
                        Text(
                            "Removal applies to patches, rings, implants and hormonal IUDs."
                        )
                            .font(.footnote)
                    }
                }
                if model.asksLastPeriodStart && model.canOfferLastPeriod {
                    Section {
                        if let note = model.dateNote { Text(note).font(.footnote) }
                        Toggle("I know when my last period started", isOn: $model.knowsLastPeriod)
                        if model.knowsLastPeriod {
                            DatePicker(
                                "First day", selection: $model.lastPeriodStart, in: model.dateRange,
                                displayedComponents: .date
                            )
                            if let note = model.selectionNote { Text(note).font(.footnote) }
                        }
                    }
                    Section("What more records add") {
                        ForEach(model.unlocks, id: \.self) { Text($0) }
                    }
                }
            }
            .navigationTitle("Cycle set-up")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!model.canSave)
                }
            }
        }
        .interactiveDismissDisabled(model.isSaving)
        .task { await model.load() }
    }

    private func save() {
        Task {
            // A failure may have saved the situation, so the screen is read again either way.
            let saved = await model.save()
            onSaved()
            if saved { dismiss() }
        }
    }
}
