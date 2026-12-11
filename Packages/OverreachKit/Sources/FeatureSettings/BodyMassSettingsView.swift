import DesignSystem
import PresentationKit
import SettingsPresentation
import SwiftUI

public struct BodyMassSettingsView: View {
    @State private var model: BodyMassSettingsModel

    public init(model: BodyMassSettingsModel) {
        _model = State(initialValue: model)
    }

    public var body: some View {
        Form {
            Section {
                Toggle("Use body-mass trend", isOn: Binding(
                    get: { model.isEnabled },
                    set: { enabled in Task { await model.setEnabled(enabled) } }
                ))
                .disabled(!model.canEdit)
            } footer: {
                Text("Reads body mass from Apple Health only when enabled. No food, calorie or water data is read.")
                Text("Readings stay on this device and are excluded from backups, reports and AI context.")
            }
            if model.isEnabled {
                Section {
                    Toggle("I am changing weight on purpose", isOn: Binding(
                        get: { model.isIntentionalChange },
                        set: { intentional in Task { await model.setIntentionalChange(intentional) } }
                    ))
                    .disabled(!model.canEdit)
                    if let status = model.status { Text(status).foregroundStyle(.secondary) }
                } footer: {
                    Text("Pauses the body-mass signal for eight weeks. You can turn it back on sooner.")
                    Text(
                        """
                        Compares two 14-day medians. A decline of at least two percent is a heuristic, not a diagnosis.
                        """
                    )
                    Text(HealthAdviceText.disclaimer)
                }
            }
            Section {
                Toggle("Don't show fuelling cues", isOn: Binding(
                    get: { model.fuellingContext.cuesDisabled },
                    set: { value in Task { await model.setCuesDisabled(value) } }
                ))
                Toggle("I need medical advice about these signs", isOn: Binding(
                    get: { model.fuellingContext.needsClinician },
                    set: { value in Task { await model.setNeedsClinician(value) } }
                ))
            } footer: {
                Text(model.fuellingHelp)
                Text(
                    """
                    This report shows a clinician message in Today and Assistant until you clear it. It is not a \
                    screening test.
                    """
                )
                Text(HealthAdviceText.disclaimer)
            }
            .disabled(!model.canEdit)
            if model.tracksNaturalCycle {
                Section {
                    Toggle("My period records are complete", isOn: Binding(
                        get: { model.fuellingContext.cycleRecordsCompleteFrom != nil },
                        set: { value in Task { await model.setCycleCoverage(value ? model.cycleCoverageDate : nil) } }
                    ))
                    if model.fuellingContext.cycleRecordsCompleteFrom != nil {
                        DatePicker("Complete since", selection: Binding(
                            get: { model.cycleCoverageDate },
                            set: { value in Task { await model.setCycleCoverage(value) } }
                        ), in: ...Date(), displayedComponents: .date)
                    }
                    Toggle("My cycles were previously irregular", isOn: Binding(
                        get: { model.fuellingContext.previouslyIrregular },
                        set: { value in Task { await model.setPreviouslyIrregular(value) } }
                    ))
                    Toggle("Pregnancy or breastfeeding applies", isOn: Binding(
                        get: { model.fuellingContext.pregnancyOrBreastfeeding },
                        set: { value in Task { await model.setPregnancyOrBreastfeeding(value) } }
                    ))
                } header: {
                    Text("Period record coverage")
                } footer: {
                    Text(
                        """
                        Confirm only the time with complete Apple Health records. Missing imports do not mean missing \
                        periods. Pregnancy or breastfeeding turns off these cycle checks.
                        """
                    )
                }
                .disabled(!model.canEdit)
            }
            if let error = model.errorMessage {
                Section {
                    InlineNotice(Text(error), tone: .critical) { Task { await model.load() } }
                }
            }
        }
        .navigationTitle("Body-mass context")
        .task { await model.load() }
    }
}
