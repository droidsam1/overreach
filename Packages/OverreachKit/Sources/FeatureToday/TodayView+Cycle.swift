import DesignSystem
import Domain
import PresentationKit
import SwiftUI
import TodayPresentation

extension TodayView {
    /// The questions answered about today itself.
    @ViewBuilder func todayAnswerPrompt(_ prompt: TodayPrompt) -> some View {
        if prompt == .periodFlow { periodFlowPrompt } else { quickCheckInPrompt }
    }

    /// The one-tap flow question in the pending-prompt slot.
    private var periodFlowPrompt: some View {
        TodayPromptCard(title: Text("Any bleeding today?"), dismiss: model.dismissPendingPrompt) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: Spacing.small)], spacing: Spacing.small) {
                ForEach(TodayModel.flowAnswers, id: \.self) { flow in
                    Button {
                        Task { await model.answerPeriodFlow(flow) }
                    } label: {
                        Text(verbatim: flow.displayName).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }
        }
    }

    /// The session options of a day with symptoms, under the hero's button.
    @ViewBuilder var cycleOptionsMenu: some View {
        if model.showsCycleOptions(continuing: workoutContinuation) {
            Menu {
                ForEach(model.cycleOptions, id: \.self) { option in
                    Button {
                        chooseCycleOption(option) {}
                    } label: {
                        if model.cycleOption == option {
                            Label(model.cycleOptionTitle(option), systemImage: "checkmark")
                        } else {
                            Text(verbatim: model.cycleOptionTitle(option))
                        }
                    }
                }
                if model.showsOtherOptions {
                    Button("Optional run or lift") { showsOptions = true }
                }
            } label: {
                Text("Other options").frame(maxWidth: .infinity, minHeight: 44)
            }
            .accessibilityIdentifier("today.cycle.options")
        }
    }

    /// Saves the choice, then continues only if it was stored.
    func chooseCycleOption(_ option: CycleSessionOption, then action: @escaping () -> Void) {
        Task {
            await model.chooseCycleOption(option)
            if model.choiceSaveError == nil { action() }
        }
    }
}
