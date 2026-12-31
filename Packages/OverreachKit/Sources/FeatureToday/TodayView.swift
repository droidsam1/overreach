import DesignSystem
import Domain
import PresentationKit
import SwiftUI
import TodayPresentation

/// "How should I train today?" — readiness, key recovery metrics and (phase 3) today's proposed session.
public struct TodayView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) var typeSize
    @State var model: TodayModel
    @State var savedCheckInCount = 0
    @State var savingEnergy: Int?
    @State var checkInSheet: CheckInModel?
    @State var showsRun = false
    @State var showsRunOffer = false
    @State var showsWhy = false
    @State var showsOptions = false
    @State var revealedOptions: Set<TodayOptionCard.Kind> = []
    @State private var showsForecast = false
    var forecastModel: TodayForecastModel?
    var forecastSettings: (() -> AnyView)?
    var forecastDiagnostics: ((UUID) -> Void)?
    var trainingDiagnostics: ((UUID) -> Void)?
    @State var painPrompt: RunPainPrompt?
    @State var savingRunEffort = false
    @State var runEffortSaveFailed = false
    @State var followUpCard: DeloadFollowUpCard?
    let onConnectGarmin: () -> Void
    let recoveryHistory: (() -> AnyView)?
    private var settingsDestination: (() -> AnyView)?
    private var showsSettings = Binding.constant(false)
    private var settingsBadgeCount = 0
    var onStartStrength: ((Routine, RotationAdjustment.Outcome?, Bool, Bool) -> Void)?
    private var onReviewWeekReplan: (() -> Void)?
    var onReviewPostMarathon: (() -> Void)?
    var onReviewRunMove: ((PlannedRun, CalendarDay) -> Void)?
    var onReviewCompletedSession: ((TodayCompletedSession.Reference) -> Void)?
    var onReviewPlannedOccurrence: ((TodayPlannedOccurrence) -> Void)?

    let workoutContinuation: TodayModel.WorkoutContinuation?
    let onOpenTrain: () -> Void
    let onOpenHistory: () -> Void
    let onOpenRecovery: () -> Void

    public init(
        model: TodayModel, workoutContinuation: TodayModel.WorkoutContinuation? = nil,
        onOpenTrain: @escaping () -> Void = {}, onOpenHistory: @escaping () -> Void = {},
        onOpenRecovery: @escaping () -> Void = {},
        onConnectGarmin: @escaping () -> Void = {}
    ) {
        _model = State(initialValue: model)
        self.workoutContinuation = workoutContinuation
        self.onOpenTrain = onOpenTrain
        self.onOpenHistory = onOpenHistory
        self.onOpenRecovery = onOpenRecovery
        self.onConnectGarmin = onConnectGarmin
        recoveryHistory = nil
    }

    public init<RecoveryHistory: View>(
        model: TodayModel, workoutContinuation: TodayModel.WorkoutContinuation? = nil,
        onOpenTrain: @escaping () -> Void = {}, onOpenHistory: @escaping () -> Void = {},
        onOpenRecovery: @escaping () -> Void = {},
        onConnectGarmin: @escaping () -> Void = {},
        @ViewBuilder recoveryHistory: @escaping () -> RecoveryHistory
    ) {
        _model = State(initialValue: model)
        self.workoutContinuation = workoutContinuation
        self.onOpenTrain = onOpenTrain
        self.onOpenHistory = onOpenHistory
        self.onOpenRecovery = onOpenRecovery
        self.onConnectGarmin = onConnectGarmin
        self.recoveryHistory = { AnyView(recoveryHistory()) }
    }

    public func settingsButton<Destination: View>(
        isPresented: Binding<Bool>, badgeCount: Int, @ViewBuilder destination: @escaping () -> Destination
    ) -> TodayView {
        var copy = self
        copy.showsSettings = isPresented
        copy.settingsDestination = { AnyView(destination()) }
        copy.settingsBadgeCount = badgeCount
        return copy
    }

    public func diagnostics(_ action: @escaping (UUID) -> Void) -> TodayView {
        var copy = self
        copy.trainingDiagnostics = action
        return copy
    }

    public func weatherForecast<Settings: View>(
        _ model: TodayForecastModel?, onDiagnostics: ((UUID) -> Void)? = nil,
        @ViewBuilder settings: @escaping () -> Settings
    ) -> TodayView {
        var copy = self
        copy.forecastDiagnostics = onDiagnostics
        copy.forecastModel = model
        copy.forecastSettings = { AnyView(settings()) }
        return copy
    }

    public func startStrength(
        _ action: @escaping (Routine, RotationAdjustment.Outcome?, Bool, Bool) -> Void
    ) -> TodayView {
        var copy = self
        copy.onStartStrength = action
        return copy
    }

    public func reviewRunMove(_ action: @escaping (PlannedRun, CalendarDay) -> Void) -> TodayView {
        var copy = self
        copy.onReviewRunMove = action
        return copy
    }

    public func reviewCompletedSession(
        _ action: @escaping (TodayCompletedSession.Reference) -> Void
    ) -> TodayView {
        var copy = self
        copy.onReviewCompletedSession = action
        return copy
    }

    public func reviewPlannedOccurrence(_ action: @escaping (TodayPlannedOccurrence) -> Void) -> TodayView {
        var copy = self
        copy.onReviewPlannedOccurrence = action
        return copy
    }

    public func reviewWeekReplan(_ action: @escaping () -> Void) -> TodayView {
        var copy = self
        copy.onReviewWeekReplan = action
        return copy
    }

    public func reviewPostMarathon(_ action: @escaping () -> Void) -> TodayView {
        var copy = self
        copy.onReviewPostMarathon = action
        return copy
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.large) {
                    choiceNotice
                    effortContextCard
                    visibleBlocks
                }
                .padding(Spacing.medium)
            }
            .scrollIndicators(.hidden)
            .navigationTitle("Today")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.large)
            #endif
            .haptic(.completed, trigger: savedCheckInCount)
            .toolbar {
                // The forecast offers run windows, which a referral hides.
                if let forecastModel, model.showsTrainingGuidance {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            showsForecast = true
                        } label: {
                            TodayWeatherToolbarLabel(model: forecastModel)
                        }
                        .accessibilityLabel(Text(verbatim: forecastModel.toolbarAccessibilityLabel))
                        .accessibilityValue(Text(verbatim: forecastModel.toolbarAccessibilityValue))
                    }
                }
                if let title = model.checkInToolbarTitle {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            checkInSheet = model.makeCheckInModel()
                        } label: {
                            Label(title, systemImage: "face.smiling")
                        }
                    }
                }
                if settingsDestination != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            showsSettings.wrappedValue = true
                        } label: {
                            Label("Settings", systemImage: Symbols.settings)
                                .overlay(alignment: .topTrailing) {
                                    if settingsBadgeCount > 0 {
                                        Circle()
                                            .fill(StatusTone.critical.accent)
                                            .frame(width: 8, height: 8)
                                            .accessibilityHidden(true)
                                    }
                                }
                        }
                        .accessibilityValue(Text(verbatim: settingsBadgeCount > 0 ? String(settingsBadgeCount) : ""))
                    }
                }
            }
            .navigationDestination(isPresented: showsSettings) {
                settingsDestination?()
            }
            .navigationDestination(isPresented: $showsForecast) {
                if let forecastModel {
                    TodayForecastView(model: forecastModel, onDiagnostics: forecastDiagnostics) { forecastSettings?() }
                }
            }
            .navigationDestination(isPresented: $showsWhy) { whyScreen }
            .navigationDestination(isPresented: $showsOptions) { optionsScreen }
            .navigationDestination(isPresented: $showsRunOffer) {
                if let offer = model.runOffer { runOfferDetails(offer) }
            }
            .navigationDestination(isPresented: $showsRun) { runDetails }
            .sheet(item: $painPrompt) { prompt in RunPainSheet(model: model, prompt: prompt) }
            .sheet(isPresented: Binding(
                get: { followUpCard != nil }, set: { if !$0 { followUpCard = nil } }
            )) {
                if let followUpCard {
                    DeloadFollowUpView(card: followUpCard, model: model, reviewRecovery: onOpenRecovery)
                }
            }
            .sheet(item: $checkInSheet) { sheet in
                CheckInView(model: sheet) {
                    savedCheckInCount += 1
                    model.recordWarmUpQuestionSaved(sheet)
                    Task { await model.reloadAfterCheckInSaved(continuing: workoutContinuation) }
                }
            }
            .onChange(of: model.sectionHintCandidates) { model.updateSectionHints() }
            .task(id: scenePhase) { if scenePhase == .active { await reload() } }
            .task { await model.observeGarminUpdates() }
            .task { await forecastModel?.load() }
            .refreshable { await reload() }
        }
    }

    private var visibleBlocks: some View {
        ForEach(model.visibleBlocks(continuing: workoutContinuation), id: \.self) { block in
            visibleBlock(block)
        }
    }

    @ViewBuilder private func visibleBlock(_ block: TodayModel.Block) -> some View {
        switch block {
        case .hero:
            header
            primaryDecision
            TodayRunLinkSuggestions(model: model)
                .onAppear {
                    if let kind = heroFeedbackKind { model.recordRotationFeedbackShown(kind) }
                }
                .onChange(of: heroFeedbackKind) { _, kind in
                    if let kind { model.recordRotationFeedbackShown(kind) }
                }
        case .scheduledPlan:
            todayWeekCard
        case .pendingPrompt:
            if let prompt = model.pendingPrompt(continuing: workoutContinuation) {
                pendingPrompt(prompt)
            }
        case .linkRow:
            linkRow
        }
    }

    private func reload() async {
        await model.load()
        model.updateSectionHints()
    }

    /// The one secondary prompt under the hero (ADR-0041).
    @ViewBuilder private func pendingPrompt(_ prompt: TodayPrompt) -> some View {
        switch prompt {
        case .sourceFailure:
            TodayPromptCard(title: Text("Source update failed"), dismiss: model.dismissPendingPrompt) {
                sourceFailurePrompt
            }
        case .confirmBreak:
            if case let .confirmBreak(period)? = model.deloadAdvice?.state { breakPrompt(period) }
        case .dogRun:
            if let question = model.dogRunQuestion {
                DogCompanionQuestionCard(
                    title: question.text, detail: question.detail, dismiss: model.dismissPendingPrompt
                ) {
                    model.answerDogRun(question, withDog: $0)
                }
            }
        case .periodFlow, .checkIn:
            todayAnswerPrompt(prompt)
        case .deloadFollowUp:
            deloadFollowUpPrompt
        case .connectHealth:
            TodayPromptCard(
                title: Text("Apple Health"), detail: Text("Use health data to inform your training recommendation."),
                dismiss: model.dismissPendingPrompt
            ) {
                connectHealth(prominent: false)
            }
        case .connectGarmin:
            TodayPromptCard(
                title: Text("Garmin"), detail: Text("Use health data to inform your training recommendation."),
                dismiss: model.dismissPendingPrompt
            ) {
                connectGarmin(prominent: false)
            }
        case .dogWalk:
            if let question = model.dogWalkQuestion {
                DogCompanionQuestionCard(
                    title: question.text, detail: question.detail, dismiss: model.dismissPendingPrompt
                ) {
                    model.answerDogWalk(withDog: $0)
                }
            }
        case .rotationOffer:
            if let offer = model.rotationOffer {
                rotationOfferLine(offer)
                    .onAppear { model.recordRotationFeedbackShown(offer.kind) }
                    .onChange(of: offer.kind) { _, kind in model.recordRotationFeedbackShown(kind) }
            }
        case .runPain, .runEffort:
            recentRunPrompt(prompt)
        case .weekReplan:
            if let reason = model.weekReplanReason, let onReviewWeekReplan {
                TodayPromptCard(
                    title: Text("Adjust this week?"), detail: Text(verbatim: reason),
                    dismiss: model.dismissPendingPrompt
                ) {
                    Button("Review changes", action: onReviewWeekReplan)
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
        case .postMarathonReturn:
            postMarathonPrompt
        case .runOffer:
            if let offer = model.runOffer { runOfferLine(offer) }
        case .profileQuestion:
            profileQuestionPrompt
        }
    }

    var primary: TodayModel.NextAction {
        model.nextAction(continuing: workoutContinuation)
    }
    private var heroFeedbackKind: RotationFeedback.Kind? {
        workoutContinuation == nil ? model.heroRotationFeedbackKind : nil
    }
    @ViewBuilder private var primaryDecision: some View {
        if let title = model.primaryActionTitle(continuing: workoutContinuation),
           model.doneToday(continuing: workoutContinuation) != nil {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                TodayHero(
                    model: model, done: model.doneToday(continuing: workoutContinuation),
                    continuing: workoutContinuation,
                    openWhy: { showsWhy = true }, action: { EmptyView() }
                )
                primaryAction(title).frame(maxWidth: .infinity)
            }
        } else if let title = model.primaryActionTitle(continuing: workoutContinuation) {
            TodayHero(
                model: model, done: model.doneToday(continuing: workoutContinuation), continuing: workoutContinuation,
                openWhy: { showsWhy = true },
                action: {
                    primaryAction(title)
                    cycleOptionsMenu
                    if case .continueWorkout = primary, case let .resume(name) = workoutContinuation {
                        Text(name).font(.subheadline)
                    }
                }
            )
        } else if model.cycleReferralReason != nil {
            // A clinician referral leaves no action; the urgent one must still be read.
            TodayHero(
                model: model, done: nil, continuing: workoutContinuation,
                openWhy: { showsWhy = true }, action: { EmptyView() }
            )
        } else {
            TodayHeroPlaceholder(completed: model.completedTrainingToday)
        }
    }

    @ViewBuilder private func primaryAction(_ title: String) -> some View {
        switch primary {
        case .continueWorkout, .train:
            actionButton(Text(title), symbol: Symbols.strength, prominent: true, action: onOpenTrain)
        case .loading:
            LoadingState("Loading Today…")
        case let .startStrength(routine):
            actionButton(Text(title), symbol: Symbols.strength, prominent: true) {
                startRecommendedStrength(routine)
            }
        case let .byEffort(routine):
            actionButton(Text(title), symbol: Symbols.strength, prominent: true) {
                chooseCycleOption(.byEffort) { startRecommendedStrength(routine) }
            }
        case .symptomEasyRun:
            actionButton(Text(title), symbol: Symbols.run, prominent: true) {
                chooseCycleOption(.easyRun) { showsRun = true }
            }
        case .runEasy, .reviewRun:
            actionButton(Text(title), symbol: Symbols.run, prominent: true) { showsRun = true }
        case .rest:
            actionButton(Text(title), symbol: Symbols.rest, prominent: true) {
                Task { await model.logRest() }
            }
        case .restLogged:
            actionButton(Text(title), symbol: "arrow.uturn.backward", prominent: false) {
                Task { await model.undoRest() }
            }
        case .trainedToday:
            actionButton(Text(title), symbol: "plus", prominent: false, action: onOpenTrain)
        case .deload:
            primaryDeload(title: title)
        case .checkIn:
            checkIn(prominent: true, title: title)
        case .retry:
            actionButton(Text(title), symbol: "arrow.clockwise", prominent: true) {
                Task { await model.load() }
            }
            .disabled(model.isLoading)
        case .connectHealth:
            connectHealth(prominent: true, title: Text(title))
        case .connectGarmin:
            actionButton(
                Text(title), symbol: "applewatch.radiowaves.left.and.right", prominent: true, action: onConnectGarmin
            )
        }
    }
}

#if DEBUG
/// Sample data for previews.
struct PreviewMetricsSource: MetricsSource {
    let kind: DataSourceKind = .garmin
    /// HRV of the last nights; the earlier ones are 43 ms. Below the baseline gives an amber day.
    var recentHRV = 34.0
    /// Never answers, to preview the loading state.
    var neverAnswers = false

    func isAvailable() async -> Bool { true }

    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        if neverAnswers { try await Task.sleep(for: .seconds(3_600)) }
        let calendar = Calendar.current
        return (0...25).map { offset in
            let day = range.upperBound.adding(days: -offset, calendar: calendar)
            var metrics = DailyMetrics(day: day, sources: [.garmin])
            metrics.hrvRMSSDMs = offset < 4 ? recentHRV : 43
            metrics.restingHeartRate = offset == 0 ? 60 : 59
            if offset == 0 {
                metrics.sleepSeconds = 7.6 * 3_600
                metrics.bodyBatteryHigh = 64
            }
            return metrics
        }.filter { range.contains($0.day) }
    }

    func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        [RunActivity(id: kind.rawValue, source: kind, startedAt: end.addingTimeInterval(-25 * 3_600),
                     durationSeconds: 1_800, distanceMeters: 5_000, averageHeartRate: 145)]
    }
}

#Preview("Amber") {
    TodayView(model: TodayModel(sources: [PreviewMetricsSource()]))
}

#Preview("Green") {
    TodayView(model: TodayModel(sources: [PreviewMetricsSource(recentHRV: 43)]))
}

#Preview("Unknown") {
    TodayView(model: TodayModel(sources: []))
}

#Preview("Loading") {
    TodayView(model: TodayModel(sources: [PreviewMetricsSource(neverAnswers: true)]))
}

#Preview("Amber · Dark") {
    TodayView(model: TodayModel(sources: [PreviewMetricsSource()]))
        .preferredColorScheme(.dark)
}

#Preview("Green · Largest text in dark mode") {
    TodayView(model: TodayModel(sources: [PreviewMetricsSource(recentHRV: 43)]))
        .environment(\.dynamicTypeSize, .accessibility5)
        .preferredColorScheme(.dark)
}
#endif

extension ReadingLinkItem {
    /// The display values of a curated reading (ADR-0030).
    init(_ reading: Reading) {
        self.init(url: reading.url, title: reading.title, detail: reading.detail(), note: reading.note)
    }
}
