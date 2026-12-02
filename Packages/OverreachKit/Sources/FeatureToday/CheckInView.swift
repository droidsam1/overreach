import DesignSystem
import PresentationKit
import SwiftUI
import TodayPresentation

/// The daily check-in: sick, energy, soreness and a note. Renders `CheckInModel`; `onSaved` reloads Today.
struct CheckInView: View {
    @Bindable var model: CheckInModel
    let onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var painPath: [PainStep] = []
    @State private var detailsOpen: Bool
    @State private var anythingElseOpen: Bool

    init(model: CheckInModel, onSaved: @escaping () -> Void) {
        self.model = model
        self.onSaved = onSaved
        _detailsOpen = State(initialValue: model.detailsExpandedByDefault)
        _anythingElseOpen = State(initialValue: model.anythingElseExpandedByDefault)
    }

    /// An inline list of one-of-many answers: the context, deviation and warm-up questions.
    private func question<Value: Hashable & Sendable>(
        _ title: String, selection: Binding<Value?>, options: [Option<Value>]
    ) -> some View {
        Section {
            Picker(selection: selection) {
                ForEach(options) { option in
                    Text(option.name).tag(Optional(option.value))
                }
            } label: {
                Text(title)
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } header: {
            Text(title)
        }
    }

    private func scale(_ title: LocalizedStringKey, options: [ScaleOption], selection: Binding<Int?>) -> some View {
        Section(title) {
            answerScale(options, selection: selection)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
    }

    private var hasPain: Binding<Bool> {
        Binding(
            get: { model.reportsLocalizedPain },
            set: { isOn in
                model.reportsLocalizedPain = isOn
                if isOn, model.pain.zone == nil { painPath = [.area] }
            }
        )
    }

    private var painSection: some View {
        Section {
            Picker(model.painYesNoTitle, selection: hasPain) {
                ForEach(model.painYesNoOptions.reversed()) { option in
                    Text(option.name).tag(option.value)
                }
            }
            .pickerStyle(.segmented)
            .frame(minHeight: 44)
            if model.reportsLocalizedPain {
                Button {
                    painPath = [.area]
                } label: {
                    HStack {
                        Text(model.painSummary ?? model.painZoneTitle)
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        } header: {
            Text(model.painYesNoTitle)
        }
    }

    private var detailsSection: some View {
        Section {
            DisclosureGroup(model.moreDetailsTitle, isExpanded: $detailsOpen) {
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    Text(CheckInModel.stressTitle).font(.subheadline)
                    answerScale(model.stressScale, selection: $model.stress)
                    Text(CheckInModel.sleepQualityTitle).font(.subheadline)
                    answerScale(model.sleepQualityScale, selection: $model.sleepQuality)
                }
                .padding(.vertical, Spacing.small)
                TextField("Anything worth remembering", text: $model.note, axis: .vertical)
                    .lineLimit(1...4)
            }
        }
    }

    /// The same symbol-and-word scale as the Today card; tapping the chosen answer again clears it.
    private func answerScale(_ options: [ScaleOption], selection: Binding<Int?>) -> some View {
        AnswerScale(
            options: options.map { AnswerOption(id: String($0.value), symbolName: $0.symbolName, label: $0.name) },
            selectedID: selection.wrappedValue.map(String.init)
        ) { id in
            if let value = Int(id) { selection.wrappedValue = CheckInModel.toggled(selection.wrappedValue, value) }
        }
    }

    private var anythingElseSection: some View {
        Section {
            DisclosureGroup(model.anythingElseTitle, isExpanded: $anythingElseOpen) {
                Toggle("I'm sick", isOn: $model.isSick)
                Toggle(
                    "Chest discomfort, unusual breathlessness or dizziness", isOn: $model.hasExerciseWarningSigns
                )
            }
        } footer: {
            Text("Mark sick if you have a fever or feel ill today.")
        }
    }

    @ViewBuilder private var contextSection: some View {
        if let title = model.contextQuestionTitle {
            question(title, selection: $model.contextAnswer, options: model.contextOptions)
        }
    }

    @ViewBuilder private var deviationSection: some View {
        if let title = model.deviationQuestionTitle {
            question(title, selection: $model.deviationCause, options: model.deviationOptions)
        }
    }

    @ViewBuilder private var legResponseSection: some View {
        if let title = model.legResponseQuestionTitle {
            question(title, selection: $model.legResponse, options: model.legResponseOptions)
        }
    }

    @ViewBuilder private func sectionView(_ section: CheckInSection) -> some View {
        switch section {
        case .context: contextSection
        case .deviation: deviationSection
        case .legResponse: legResponseSection
        case .energy: scale("Energy", options: model.energyScaleOptions, selection: $model.energy)
        case .soreness: scale("Muscle soreness", options: model.sorenessScale, selection: $model.soreness)
        case .pain: painSection
        case .details: detailsSection
        case .anythingElse: anythingElseSection
        }
    }

    var body: some View {
        NavigationStack(path: $painPath) {
            Form {
                ForEach(model.visibleSections, id: \.self) { sectionView($0) }

                if let error = model.errorMessage {
                    Section {
                        InlineNotice(Text(error), tone: .critical)
                    }
                }
            }
            .navigationDestination(for: PainStep.self) { step in
                PainFlowView(
                    model: model, step: step,
                    advance: { painPath.append($0) },
                    finish: { painPath = [] }
                )
            }
            .navigationTitle("Check-in")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            if await model.save() {
                                onSaved()
                                dismiss()
                            }
                        }
                    }
                    .disabled(!model.canSave)
                }
            }
        }
    }
}
