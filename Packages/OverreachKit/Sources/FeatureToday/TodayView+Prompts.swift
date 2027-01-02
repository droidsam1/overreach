import DesignSystem
import Domain
import PresentationKit
import SwiftUI
import TodayPresentation

extension TodayView {
    @ViewBuilder var postMarathonPrompt: some View {
        if let assessment = model.postMarathonReturnAssessment, let onReviewPostMarathon {
            let detail = assessment.finishTimingKnown
                ? L10n.format(
                    "Review plan after confirmed marathon {1}. Coaching check, not a recovery deadline.",
                    assessment.finishDay.description
                )
                : L10n.format(
                    "Review plan after confirmed marathon {1}. Calendar day is approximate; finish timing is missing.",
                    assessment.finishDay.description
                )
            TodayPromptCard(
                title: Text("After your marathon"),
                detail: Text(detail),
                dismiss: model.dismissPendingPrompt
            ) {
                Button("Review in Plan", action: onReviewPostMarathon)
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    @ViewBuilder var profileQuestionPrompt: some View {
        if let card = model.profileQuestion {
            ProfileQuestionPrompt(
                card: card, stopRange: model.asksContraceptionStop ? model.contraceptionStopRange : nil,
                answer: { answer, stop in Task { await model.answerProfileQuestion(answer, contraceptionStop: stop) } },
                later: model.postponeProfileQuestion
            )
        }
    }

    @ViewBuilder var deloadFollowUpPrompt: some View {
        if let card = model.deloadFollowUp {
            TodayPromptCard(
                title: Text("After your planned easier week"), detail: Text(verbatim: card.summary),
                dismiss: skipDeloadFollowUp
            ) {
                Button("Review this week") { followUpCard = card }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private func skipDeloadFollowUp() {
        guard let card = model.deloadFollowUp else { return }
        Task {
            if !(await model.answerDeloadFollowUp(card, answer: .skipped)) { followUpCard = card }
        }
    }

    @ViewBuilder func recentRunPrompt(_ prompt: TodayPrompt) -> some View {
        switch prompt {
        case .runPain:
            if let prompt = model.runPainPrompt { runPainCard(prompt) }
        case .runEffort:
            if let prompt = model.runEffortPrompt {
                RunEffortCard(
                    prompt: prompt, isSaving: savingRunEffort, saveFailed: runEffortSaveFailed
                ) { (rpe, protocolName, conditionsComparable, progressionComparable) in
                    savingRunEffort = true
                    runEffortSaveFailed = false
                    Task {
                        let saved = await model.saveRunEffort(
                            prompt, rpe: rpe, easyRunProtocol: protocolName,
                            conditionsComparable: conditionsComparable,
                            progressionComparable: progressionComparable
                        )
                        savingRunEffort = false
                        runEffortSaveFailed = !saved
                    }
                }
            }
        default: EmptyView()
        }
    }

    var quickCheckInPrompt: some View {
        TodayPromptCard(
            title: Text(model.checkInButtonTitle),
            detail: model.checkInAsksOnlyDeviationCause
                ? nil : Text("Your answer can change today's recommendation."),
            dismiss: model.dismissPendingPrompt
        ) {
            if model.checkInAsksOnlyDeviationCause {
                Button("Check in") { checkInSheet = model.makeCheckInModel() }
                    .buttonStyle(SecondaryButtonStyle())
            } else {
                quickEnergyScale
            }
        }
        .disabled(savingEnergy != nil)
    }

    @ViewBuilder private var quickEnergyScale: some View {
        AnswerScale(
            options: model.quickCheckIn.map {
                AnswerOption(id: String($0.value), symbolName: $0.symbolName, label: $0.name)
            },
            selectedID: (savingEnergy ?? model.checkIn?.energy).map { String($0) },
            playsSelectionFeedback: false
        ) { id in
            guard savingEnergy == nil, let answer = Int(id) else { return }
            savingEnergy = answer
            Task {
                if await model.answerQuickCheckIn(answer, continuing: workoutContinuation) {
                    savedCheckInCount += 1
                }
                if model.quickCheckInNeedsDetails || model.checkIn?.energy != answer {
                    let sheet = model.makeCheckInModel()
                    sheet?.energy = answer
                    checkInSheet = sheet
                }
                savingEnergy = nil
            }
        }
        if let summary = model.checkInSummary {
            Text(summary).font(.caption).foregroundStyle(.secondary)
        }
        Button(model.quickCheckInMoreTitle) { checkInSheet = model.makeCheckInModel() }
            .controlSize(.large)
    }

    @ViewBuilder var sourceFailurePrompt: some View {
        if let note = model.trainingReadNote {
            Label(note, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.secondary)
        }
        if model.showsSourceWarning {
            InlineNotice(Text(model.sourceWarningMessage), tone: .critical)
            DisclosureGroup("Technical details") {
                if let detail = model.sourceWarningDetail {
                    Text(detail).font(.footnote).textSelection(.enabled)
                }
            }
            .font(.footnote)
            Button("Dismiss", systemImage: "xmark") { model.dismissSourceWarning() }
                .labelStyle(.iconOnly)
                .accessibilityLabel("Dismiss")
        }
        if model.showsSourceWarning || model.trainingReadNote != nil,
           let id = model.diagnosticAttemptID, let trainingDiagnostics {
            Button("View diagnostic details") { trainingDiagnostics(id) }
        }
        retryLoad(prominent: false)
    }

    func breakPrompt(_ period: DeloadAdvice.DetectedBreak) -> some View {
        TodayPromptCard(
            title: Text("Did you already take a break?"), detail: Text(period.details.reason),
            dismiss: model.dismissPendingPrompt
        ) {
            Text(period.details.dates).font(.subheadline)
            if let strength = period.details.strength { Text(strength).font(.subheadline) }
            if let running = period.details.running { Text(running).font(.subheadline) }
            ViewThatFits(in: .horizontal) {
                HStack { breakAnswers }
                VStack(alignment: .leading, spacing: Spacing.small) { breakAnswers }
            }
            .buttonStyle(SecondaryButtonStyle())
        }
    }

    @ViewBuilder var breakAnswers: some View {
        Button("Yes, it was rest") { Task { await model.reviewBreak(accepted: true) } }
        Button("No") { Task { await model.reviewBreak(accepted: false) } }
    }

    func connectHealth(
        prominent: Bool, title: Text = Text("Connect Apple Health")
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            actionButton(title, symbol: Symbols.rest, prominent: prominent) {
                Task { await model.connectHealth() }
            }

            DisclosureGroup("About Apple Health data") {
                Text("""
                    Sleep, HRV, resting heart rate and steps come from Apple Health: from an Apple Watch, \
                    from Garmin Connect (turn on Apple Health in its settings) or from the iPhone itself. \
                    If you already allowed it, check Health → Sharing → Apps → Overreach.
                    """)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, Spacing.xSmall)
            }
            if let error = model.accessError {
                StatusLabel(title: error, tone: .critical)
                    .font(.footnote)
            }
        }
    }

    private func runPainCard(_ prompt: RunPainPrompt) -> some View {
        Card(radius: Radius.tile) {
            Button { painPrompt = prompt } label: {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text(prompt.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(prompt.summary).font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
        }
    }

    func checkIn(prominent: Bool, title: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            actionButton(
                Text(title ?? model.checkInButtonTitle), symbol: "face.smiling", prominent: prominent
            ) {
                checkInSheet = model.makeCheckInModel()
            }
            .controlSize(.large)
            if let summary = model.checkInSummary {
                Text(summary).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
