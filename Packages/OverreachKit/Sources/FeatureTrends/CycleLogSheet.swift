import DesignSystem
import Domain
import SwiftUI
import TrendsPresentation

/// The log of one day. Every answer is optional; tapping a selected one takes it back.
struct CycleLogSheet: View {
    @State private var model: CycleLogModel
    @State private var confirmsDelete = false
    @State private var confirmsDeleteAll = false
    @Environment(\.dismiss) private var dismiss
    private let onSaved: () -> Void

    init(model: CycleLogModel, onSaved: @escaping () -> Void) {
        _model = State(initialValue: model)
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            Form {
                if let message = model.errorMessage {
                    Section {
                        Text(message).foregroundStyle(.primary)
                        if !model.isLoaded { Button("Try again") { Task { await model.load() } } }
                    }
                }
                if let dayText = model.dayText {
                    Section { Text(dayText).font(.headline) }
                }
                if model.isLoaded {
                    flowSection
                    symptomSection
                    moreSection
                    if model.canDelete { deleteSection }
                    deleteAllSection
                }
            }
            .navigationTitle("Cycle log")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { finish { await model.save() } }
                        .disabled(!model.canSave)
                }
            }
        }
        .interactiveDismissDisabled(model.isSaving)
        .task { await model.load() }
    }

    private var flowSection: some View {
        @Bindable var model = model
        return Section("Flow") {
            CycleChips(
                options: model.flowOptions.map { ($0.value, $0.name) },
                isSelected: { model.flow == $0 },
                select: { model.flow = model.flow == $0 ? nil : $0 }
            )
            if model.offersPeriodStart {
                Toggle("My period started this day", isOn: $model.isPeriodStart)
            }
        }
    }

    private var symptomSection: some View {
        Section("Symptoms") {
            ForEach(CycleLogModel.Symptom.allCases, id: \.self) { symptom in
                VStack(alignment: .leading, spacing: Spacing.small) {
                    Text(symptom.name).font(.subheadline.weight(.semibold))
                    CycleChips(
                        options: model.severityOptions.map { ($0.value, $0.name) },
                        context: symptom.name,
                        isSelected: { model.severity(of: symptom) == $0 },
                        select: { model.setSeverity(model.severity(of: symptom) == $0 ? nil : $0, of: symptom) }
                    )
                }
            }
        }
    }

    private var moreSection: some View {
        @Bindable var model = model
        return Section {
            DisclosureGroup {
                CycleChips(
                    options: model.lhTestOptions.map { ($0.value, $0.name) },
                    isSelected: { model.lhTest == $0 },
                    select: { model.lhTest = model.lhTest == $0 ? nil : $0 }
                )
            } label: {
                disclosureLabel("LH test")
            }
            DisclosureGroup {
                ForEach(model.signOptions) { option in
                    Toggle(option.name, isOn: Binding(
                        get: { model.isSelected(option.value) },
                        set: { model.setSign(option.value, isSelected: $0) }
                    ))
                }
            } label: {
                disclosureLabel("Heavy bleeding signs and pain")
            }
            DisclosureGroup {
                TextField("Notes", text: $model.note, axis: .vertical)
            } label: {
                disclosureLabel("Notes")
            }
        }
    }

    /// Disclosure labels centre their wrapped lines unless told otherwise.
    private func disclosureLabel(_ title: LocalizedStringKey) -> some View {
        Text(title).multilineTextAlignment(.leading)
    }

    private var deleteSection: some View {
        Section {
            Button("Delete this day's log", role: .destructive) { confirmsDelete = true }
                .confirmationDialog(
                    "Delete this day's log?", isPresented: $confirmsDelete, titleVisibility: .visible
                ) {
                    Button("Delete", role: .destructive) { finish { await model.delete() } }
                }
        }
    }

    private var deleteAllSection: some View {
        Section {
            Button("Delete all cycle data", role: .destructive) { confirmsDeleteAll = true }
                .disabled(!model.canDeleteAll)
                .confirmationDialog(
                    "Delete all cycle data?", isPresented: $confirmsDeleteAll, titleVisibility: .visible
                ) {
                    Button("Delete all", role: .destructive) { finish { await model.deleteAll() } }
                } message: {
                    Text(
                        """
                        Every day of your cycle log in Overreach is deleted. Apple Health, your settings and existing \
                        backups are not changed.
                        """
                    )
                }
        }
    }

    private func finish(_ write: @escaping () async -> Bool) {
        Task {
            if await write() {
                onSaved()
                dismiss()
            }
        }
    }
}

/// Selectable answers that wrap, so large text never truncates.
private struct CycleChips<Value: Hashable>: View {
    let options: [(Value, String)]
    /// Spoken before each answer, when the group is one of several alike.
    var context: String?
    let isSelected: (Value) -> Bool
    let select: (Value) -> Void

    @ScaledMetric(relativeTo: .subheadline) private var minimumWidth: CGFloat = 96

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: minimumWidth), spacing: Spacing.small)], spacing: Spacing.small
        ) {
            ForEach(options, id: \.0) { value, name in
                let selected = isSelected(value)
                Button {
                    select(value)
                } label: {
                    HStack(spacing: Spacing.xSmall) {
                        if selected { Image(systemName: "checkmark").accessibilityHidden(true) }
                        Text(name).multilineTextAlignment(.center)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color.secondary.opacity(selected ? 0.25 : 0.1), in: .rect(cornerRadius: Radius.tile))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.tile)
                            .strokeBorder(selected ? Color.primary : .clear, lineWidth: 2)
                    }
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(context.map { "\($0), \(name)" } ?? name)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}
