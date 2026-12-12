import DesignSystem
import PresentationKit
import SwiftUI
import TrendsPresentation

struct SleepOpportunityView: View {
    let model: SleepOpportunityModel

    var body: some View {
        if let reading = model.reading {
            Text(reading.summary).font(.subheadline)
            DisclosureGroup("Source and coverage") {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    ForEach(reading.coverage, id: \.self) { Text($0) }
                    Text("Your recorded usual sleep can differ from how much sleep you need.")
                    Text(reading.evidence)
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Spacing.xSmall)
            }
            .font(.subheadline)
        }
        switch model.step {
        case .hidden:
            if let feedback = model.feedback {
                Text(feedback).font(.subheadline).foregroundStyle(.secondary)
            }
        case .available:
            Button("Review sleep opportunity", action: model.review)
                .buttonStyle(SecondaryButtonStyle())
        case .question:
            question
        case .editing:
            editor
        case .saved:
            if let window = model.preview { saved(window) }
        }
        if model.reading != nil || model.step == .saved {
            Text(model.disclaimer).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text("Has your schedule left you less time for sleep?").font(.headline)
            Button("My schedule limits my sleep time", action: model.schedulingRestrictsSleep)
                .buttonStyle(SecondaryButtonStyle())
            Button("I have enough time for sleep", action: model.enoughOpportunity)
                .buttonStyle(SecondaryButtonStyle())
            Button("Skip", action: model.skip)
                .buttonStyle(.borderless)
                .frame(minHeight: 44)
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text("Choose one earlier bedtime").font(.headline)
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text("Planned bedtime")
                DatePicker(
                    "Planned bedtime", selection: Binding(
                        get: { model.plannedBedtime }, set: { model.setPlannedBedtime($0) }
                    )
                )
                .labelsHidden()
            }
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text("Fixed wake-up")
                DatePicker(
                    "Fixed wake-up", selection: Binding(
                        get: { model.fixedWakeUp }, set: { model.setFixedWakeUp($0) }
                    )
                )
                .labelsHidden()
            }
            Picker("Extra sleep opportunity", selection: Binding(
                get: { model.extraMinutes }, set: { model.setExtraMinutes($0) }
            )) {
                ForEach(model.minuteOptions, id: \.self) { minutes in
                    Text(L10n.format("{1} min", minutes)).tag(minutes)
                }
            }
            if let window = model.preview {
                windowRows(window)
                Toggle(isOn: Binding(get: { model.fitsSchedule }, set: { model.setFitsSchedule($0) })) {
                    if model.hasPlannedTraining {
                        Text("This window fits my planned training")
                    } else {
                        Text("This window fits my schedule")
                    }
                }
                .frame(minHeight: 44)
            } else {
                Text("Choose a future bedtime and set the next wake-up less than a day later.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Text("Save the sleep window here and keep your wake-up and training schedule.")
                .font(.footnote).foregroundStyle(.secondary)
            Button("Save sleep window") { model.confirm() }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!model.canConfirm)
            Button("No practical change this week", action: model.noPracticalChange)
                .buttonStyle(.borderless)
                .frame(minHeight: 44)
        }
        .font(.subheadline)
    }

    private func saved(_ window: SleepOpportunityModel.Window) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Label("Sleep window saved", systemImage: "checkmark").font(.headline)
            windowRows(window)
            Button("Undo sleep window", action: model.undo)
                .buttonStyle(.borderless)
                .frame(minHeight: 44)
        }
        .font(.subheadline)
    }

    private func windowRows(_ window: SleepOpportunityModel.Window) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            LabeledContent("Earlier bedtime") {
                Text(window.earlierBedtime.formatted(date: .abbreviated, time: .shortened))
            }
            LabeledContent("Fixed wake-up") {
                Text(window.fixedWakeUp.formatted(date: .abbreviated, time: .shortened))
            }
        }
    }
}
