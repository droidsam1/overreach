import DesignSystem
import Domain
import PresentationKit
import SwiftUI
import TodayPresentation

/// One screen of the guided pain flow, pushed in the check-in sheet's stack. Renders `CheckInModel`; the model
/// decides which questions and steps exist. `finish` leaves the flow, `advance` pushes the next step.
struct PainFlowView: View {
    @Bindable var model: CheckInModel
    let step: PainStep
    let advance: (PainStep) -> Void
    let finish: () -> Void

    /// A segmented control over optional answers; no segment is selected until the athlete answers.
    private func segmented<Value: Hashable & Sendable>(
        _ title: String, selection: Binding<Value?>, options: [Option<Value>]
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text(title).font(.subheadline)
            Picker(title, selection: selection) {
                ForEach(options) { option in
                    Text(option.name).tag(Optional(option.value))
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(minHeight: 44)
        }
    }

    private func inline<Value: Hashable & Sendable>(
        _ title: String, selection: Binding<Value?>, options: [Option<Value>]
    ) -> some View {
        Section(title) {
            Picker(title, selection: selection) {
                ForEach(options) { option in
                    Text(option.name).tag(Optional(option.value))
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .area:
            inline(model.painZoneTitle, selection: $model.pain.zone, options: model.painZoneOptions)
            Section {
                segmented(model.painSideTitle, selection: $model.pain.side, options: model.painSideOptions)
            }
        case .kind:
            inline(model.painQualityTitle, selection: $model.pain.quality, options: model.painQualityOptions)
            Section {
                segmented(model.painExtentTitle, selection: $model.pain.extent, options: model.painExtentOptions)
                if model.asksPainOnset {
                    segmented(model.painOnsetTitle, selection: $model.pain.onset, options: model.painOnsetOptions)
                }
            }
        case .severity:
            Section(model.painSeverityTitle) {
                AnswerScale(
                    options: model.painSeverityScale.map {
                        AnswerOption(id: String($0.value), symbolName: $0.symbolName, label: $0.name)
                    },
                    selectedID: model.painSeverityBand.map(String.init),
                    tone: .neutral
                ) { id in
                    if let band = Int(id) { model.setPainSeverityBand(band) }
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
            Section {
                segmented(
                    model.painSettledTitle, selection: $model.pain.settledOvernight, options: model.painYesNoOptions
                )
                segmented(
                    model.painStiffnessTitle, selection: $model.pain.morningStiffness, options: model.painYesNoOptions
                )
                segmented(
                    model.painLimitsTitle, selection: $model.pain.limitsMovement, options: model.painYesNoOptions
                )
                segmented(
                    model.painWorseTitle, selection: $model.pain.worseThanYesterday, options: model.painYesNoOptions
                )
            }
            if model.showsRedFlags { redFlags }
        }
    }

    private var redFlags: some View {
        Section(model.redFlagsTitle) {
            ForEach(model.redFlagOptions) { option in
                Toggle(
                    option.name,
                    isOn: Binding(
                        get: { model.isRedFlagOn(option.value) },
                        set: { model.setRedFlag(option.value, isOn: $0) }
                    )
                )
            }
        }
    }

    var body: some View {
        Form { content }
            .navigationTitle(model.painStepTitle(step))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: Spacing.small) {
                    Text(model.painStepProgress(step)).font(.footnote).foregroundStyle(.secondary)
                    Button(model.painNextTitle(from: step)) {
                        if let next = model.painStep(after: step) { advance(next) } else { finish() }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .disabled(!model.canAdvance(from: step))
                }
                .padding()
                .background(.bar)
            }
    }
}
