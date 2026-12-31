import DesignSystem
import Domain
import PresentationKit
import SwiftUI
import TodayPresentation

extension TodayView {
    @ViewBuilder var choiceNotice: some View {
        if let message = model.choiceSaveError {
            InlineNotice(Text(verbatim: message), tone: .critical,
                         retry: { Task { await model.retryChoiceSave() } })
        }
    }

    @ViewBuilder var effortContextCard: some View {
        if let effortContext = model.easyRunEffortContext {
            Card(radius: Radius.tile) {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    Text("A familiar easy run felt harder").font(.subheadline.weight(.semibold))
                    Text(verbatim: effortContext).font(.footnote).foregroundStyle(.secondary)
                    Text("Review route, weather and how you feel. Keep it conversational if useful.")
                        .font(.footnote)
                }
            }
        }
    }

    /// Level 2: everything that explains the decision. The cards of running advice, deload and movement keep
    /// their place below the reasons.
    var whyScreen: some View {
        TodayWhyView(model: model) {
            choiceNotice
            if model.showsTrainingGuidance, let option = model.runningOption, !option.isOptional {
                easyRun(option).whyExtraCard()
            }
            if model.symptomAdvice == nil, primary != .deload,
               let advice = model.deloadAdvice, !advice.isBreakConfirmation {
                deload(advice)
            }
            if !model.movementNotes.isEmpty { TodayMovement(model: model) }
            if let note = model.trainingReadNote {
                Label(note, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    /// Level 2: alternatives to the hero, a card each with its summary and one verb. The verb opens the details
    /// inside the card, so there is no third level.
    var optionsScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                choiceNotice
                ForEach(model.optionCards) { card in optionCard(card) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.medium)
        }
        .navigationTitle("Other options")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func isRevealed(_ kind: TodayOptionCard.Kind) -> Bool {
        kind == .lift ? model.showsOptionalStrength : revealedOptions.contains(kind)
    }

    private func optionCard(_ card: TodayOptionCard) -> some View {
        Card(radius: Radius.tile) {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text(card.title).font(.headline).accessibilityAddTraits(.isHeader)
                Text(card.summary).font(.subheadline).foregroundStyle(.primary)
                if isRevealed(card.kind) {
                    optionDetails(card.kind)
                } else {
                    Button(card.verb) {
                        if card.kind == .lift {
                            model.setShowsOptionalStrength(true)
                        } else {
                            revealedOptions.insert(card.kind)
                        }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }
        }
    }

    @ViewBuilder private func optionDetails(_ kind: TodayOptionCard.Kind) -> some View {
        switch kind {
        case .run:
            if let option = model.runningOption { easyRun(option) }
        case .lift:
            if let option = model.strengthOption {
                strengthDetails(option, runAdvice: model.optionalStrengthRunAdvice)
            }
        case .compareLift:
            if let option = model.strengthOption { strengthDetails(option) }
        }
    }

    func startRecommendedStrength(_ routine: Routine) {
        if let onStartStrength {
            model.recordRotationCapStarted()
            onStartStrength(routine, model.rotationCap(for: routine), model.startsFromRotationHistory(routine),
                            model.offersLightLiftChoice(for: routine))
        } else {
            onOpenTrain()
        }
    }

    /// Starts an optional routine of the block. It has no rotation cap or history to apply.
    func startOptionalRoutine(_ routine: Routine) {
        if let onStartStrength {
            onStartStrength(routine, nil, false, false)
        } else {
            onOpenTrain()
        }
    }

    @ViewBuilder func primaryDeload(title: String) -> some View {
        if let advice = model.deloadAdvice {
            deload(advice, primaryTitle: title)
        }
    }

    @ViewBuilder func actionButton(
        _ title: Text, symbol: String, prominent: Bool, action: @escaping () -> Void
    ) -> some View {
        let button = Button(action: action) { Label { title } icon: { Image(systemName: symbol) } }
        if prominent {
            button.buttonStyle(PrimaryButtonStyle(tone: model.readinessLevel.tone))
        } else {
            button.buttonStyle(SecondaryButtonStyle())
        }
    }

    func retryLoad(prominent: Bool) -> some View {
        actionButton(Text("Try again"), symbol: "arrow.clockwise", prominent: prominent) {
            Task { await model.load() }
        }
        .disabled(model.isLoading)
    }

    func connectGarmin(prominent: Bool) -> some View {
        actionButton(
            Text("Connect your Garmin"), symbol: "applewatch.radiowaves.left.and.right",
            prominent: prominent, action: onConnectGarmin
        )
    }

    private func easyRun(_ option: RunningOption, showsGoal: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            if showsGoal { Text(option.goal).font(.subheadline.weight(.semibold)) }
            if model.scheduledRunsToday.isEmpty, let plan = option.plan {
                Text(plan).font(.subheadline).foregroundStyle(.secondary)
            }
            Text(option.advice).font(.subheadline)
            if let context = option.context { Text(context).font(.caption).foregroundStyle(.secondary) }
            if let adjustment = option.adjustment {
                // Side by side, stacked when the titles no longer fit (accessibility text sizes).
                ViewThatFits(in: .horizontal) {
                    HStack { runAdjustmentAnswers(adjustment) }
                    VStack(alignment: .leading, spacing: Spacing.small) { runAdjustmentAnswers(adjustment) }
                }
                .buttonStyle(SecondaryButtonStyle())
                .padding(.vertical, Spacing.xSmall)
                if let day = adjustment.moveDay, let title = adjustment.moveTitle, let onReviewRunMove {
                    Button(title) { onReviewRunMove(adjustment.original, day) }
                }
            }
            if let evidence = option.evidence, let source = option.source {
                DisclosureGroup("Why this running option?") {
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        if let explanation = option.explanation { Text(explanation) }
                        Text(evidence).foregroundStyle(.secondary)
                        Link("Research source", destination: source)
                    }
                    .font(.caption)
                }
            }
        }
    }

    func rotationOfferLine(_ offer: TodayRotationOffer) -> some View {
        Card(radius: Radius.tile) {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text(offer.title).font(.subheadline)
                Text(offer.orderPreview).font(.footnote).foregroundStyle(.secondary)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.medium) { rotationOfferActions(offer) }
                    VStack(alignment: .leading, spacing: Spacing.small) { rotationOfferActions(offer) }
                }
                if let error = model.rotationSaveError {
                    InlineNotice(Text(error), tone: .critical)
                }
            }
        }
    }

    @ViewBuilder private func rotationOfferActions(_ offer: TodayRotationOffer) -> some View {
        Button(offer.acceptTitle) {
            Task {
                if let routine = await model.acceptRotation() { startRecommendedStrength(routine) }
            }
        }
        .disabled(model.isAcceptingRotation)
        Button(offer.dismissTitle) { model.dismissRotation() }
            .disabled(model.isAcceptingRotation)
    }

    /// The soft run offer on a rest day: the pending prompt when nothing more urgent is waiting (ADR-0041).
    func runOfferLine(_ offer: RunOffer) -> some View {
        Card(radius: Radius.tile) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: Spacing.small) { runOfferContent(offer) }
                VStack(alignment: .leading, spacing: Spacing.small) { runOfferContent(offer) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private func runOfferContent(_ offer: RunOffer) -> some View {
        Button { showsRunOffer = true } label: {
            Label(offer.summary, systemImage: Symbols.run)
                .font(.subheadline)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .accessibilityLabel(offer.accessibilityLabel)
        .accessibilityHint(Text("Opens the details"))
        Button(offer.dismissTitle) { model.dismissRunOffer() }
            .buttonStyle(SecondaryButtonStyle())
            .frame(minHeight: 44)
    }

    func runOfferDetails(_ offer: RunOffer) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                Text(offer.title).font(.headline)
                if let plan = offer.plan { Text(plan).font(.subheadline) }
                Text(offer.reason).font(.subheadline)
                if let explanation = offer.explanation {
                    Text(explanation).font(.caption).foregroundStyle(.secondary)
                }
                if let fallback = offer.fallback { Text(fallback).font(.subheadline) }
                Button(offer.dismissTitle) {
                    model.dismissRunOffer()
                    showsRunOffer = false
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.medium)
        }
        .navigationTitle("Run details")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    @ViewBuilder private func runAdjustmentAnswers(_ adjustment: RunningOption.Adjustment) -> some View {
        Button(adjustment.applyTitle) { Task { await model.applyRunningAdjustment() } }
        Button(adjustment.keepTitle) { model.keepPlannedRun() }
    }

    /// Level 2 of the run in Today's week card: the shared session detail pattern. A summary card per planned run
    /// first (no totals: nothing has been recorded yet), then the advice.
    var runDetails: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                // A referral can arrive while this screen is open.
                if model.showsTrainingGuidance {
                    choiceNotice
                    ForEach(model.scheduledRunsToday) { run in
                        SessionDetailHeader(activity: .run, title: run.title,
                            subtitle: run.status ?? L10n.text("Today"))
                    }
                    if let note = model.cycleRunNote { Text(verbatim: note).font(.subheadline) }
                    TodayRunLinkSuggestions(model: model)
                    if let forecastModel, !forecastModel.hours.isEmpty {
                        Card {
                            VStack(alignment: .leading, spacing: Spacing.small) {
                                if let note = forecastModel.currentRunHeatNote { Text(note).font(.subheadline) }
                                NavigationLink {
                                    TodayForecastView(model: forecastModel, onDiagnostics: forecastDiagnostics) {
                                        forecastSettings?()
                                    }
                                } label: {
                                    Label("Weather today", systemImage: "cloud.sun")
                                }
                                if let updated = forecastModel.updatedText {
                                    Text(updated).font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    if let option = model.runningOption {
                        if model.scheduledRunsToday.isEmpty {
                            SessionDetailHeader(activity: .run, title: option.goal, subtitle: L10n.text("Today"))
                        }
                        Card { easyRun(option, showsGoal: !model.scheduledRunsToday.isEmpty) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.medium)
        }
        .navigationTitle("Run details")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func strengthDetails(_ option: StrengthOption, runAdvice: [String] = []) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            if let heading = option.heading {
                Text(heading).font(.subheadline)
            }
            if !model.showsNextSessionInDeload {
                nextSessionPicker
            }
            if runAdvice.isEmpty {
                ForEach(option.exerciseRows) { row in
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text(row.title).font(.subheadline.weight(.semibold))
                        Text(row.reference).foregroundStyle(.secondary)
                        Text(row.suggestion)
                    }
                    .font(.subheadline)
                }
                Text(option.guidance).font(.subheadline)
                Text(option.evidence).font(.caption).foregroundStyle(.secondary)
            } else {
                ForEach(runAdvice, id: \.self) { line in
                    Text(line).font(.subheadline)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Spacing.small)
    }
}
