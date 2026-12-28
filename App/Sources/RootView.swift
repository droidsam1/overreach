import AssistantPresentation
import DesignSystem
import Domain
import ExercisesPresentation
import FeatureAssistant
import FeatureExercises
import FeatureHistory
import FeatureOnboarding
import FeaturePlan
import FeatureSettings
import FeatureToday
import FeatureTrends
import FeatureWorkout
import HistoryPresentation
import OnboardingPresentation
import PlanPresentation
import SettingsPresentation
import SwiftUI
import TodayPresentation
import UIKit
import TrendsPresentation
import WorkoutPresentation
/// Top-level navigation. Cross-feature navigation is wired here, never inside a feature.
struct RootView: View {
    enum AppTab: Hashable {
        case today, train, history, plan, recovery
    }

    private enum WorkoutReview: Hashable, Identifiable {
        case strength(UUID)
        case run(RunActivity)
        case planned(TodayPlannedOccurrence)

        var id: Self { self }
    }
    @State private var todayModel: TodayModel
    @State private var forecastModel: TodayForecastModel?
    @State private var recoveryModel: RecoveryProgressModel
    @State private var workoutModel: WorkoutModel
    @State private var routinesModel: RoutinesModel
    @State private var historyModel: HistoryModel
    @State private var showsProgressSessionReport = false
    @State private var workoutReview: WorkoutReview?
    @State private var planModel: PlanModel
    @State private var importModel: ImportModel
    @State private var backupModel: BackupModel
    @State private var trainingSettingsModel: TrainingSettingsModel
    @State var diagnosticsModel: DiagnosticsModel
    @State private var garminModel: GarminSetupModel
    @State private var exercisesModel: ExercisesModel
    @State private var onboardingModel: OnboardingModel
    @State private var whatsNewModel: WhatsNewModel
    @State private var trainingChat: TrainingChatModel
    @State private var askAIModel: AskAIModel
    @State private var planImportModel: PlanImportModel
    @State private var suggestedRun: RunningCalendarDraft?
    @State private var showsWeekReplan = false
    @State var selectedTab: AppTab
    @State private var onboardingDestination: OnboardingDestination?
    @State private var showsStrongImport = false
    @State var showsSettings = false
    @State private var planDocumentRetryToken = 0
    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.system
    @Environment(\.scenePhase) private var scenePhase
    private let container: AppContainer
    private var garminSetupInSetup: Binding<Bool> {
        Binding(
            get: { garminModel.isPresented && onboardingModel.isPresented },
            set: { if !$0 { garminModel.finish() } }
        )
    }
    private var garminSetupInApp: Binding<Bool> {
        Binding(
            get: { garminModel.isPresented && !onboardingModel.isPresented },
            set: { if !$0 { garminModel.finish() } }
        )
    }
    init(container: AppContainer) {
        self.container = container
        _todayModel = State(initialValue: container.makeTodayModel())
        _forecastModel = State(initialValue: container.makeTodayForecastModel())
        _recoveryModel = State(initialValue: container.makeRecoveryProgressModel())
        _workoutModel = State(initialValue: container.makeWorkoutModel())
        _selectedTab = State(initialValue: .today)
        _routinesModel = State(initialValue: container.makeRoutinesModel())
        _historyModel = State(initialValue: container.makeHistoryModel())
        _planModel = State(initialValue: container.makePlanModel())
        _importModel = State(initialValue: container.makeImportModel())
        _backupModel = State(initialValue: container.makeBackupModel())
        _trainingSettingsModel = State(initialValue: container.makeTrainingSettingsModel())
        _diagnosticsModel = State(initialValue: container.makeDiagnosticsModel())
        _garminModel = State(initialValue: container.makeGarminSetupModel())
        _exercisesModel = State(initialValue: container.makeExercisesModel())
        _onboardingModel = State(initialValue: container.makeOnboardingModel())
        _whatsNewModel = State(initialValue: container.makeWhatsNewModel())
        _trainingChat = State(initialValue: container.makeTrainingChatModel())
        _askAIModel = State(initialValue: container.makeAskAIModel())
        _planImportModel = State(initialValue: container.makePlanImportModel())
    }
    private var workoutContinuation: TodayModel.WorkoutContinuation? {
        if workoutModel.isSessionActive { return .resume(workoutModel.sessionName) }
        if let name = workoutModel.recoverableWorkoutName { return .resume(name) }
        if workoutModel.needsDraftRecovery { return .reviewDraft }
        return nil
    }

    private func openWorkout() {
        selectedTab = .train
        if workoutModel.canResumeWorkout {
            Task { await workoutModel.resumeSavedWorkout() }
        }
    }
    private func recoveryProgress(section: RecoveryProgressModel.Section?) -> some View {
        TrendsView(
            model: recoveryModel, section: section, onOpenStrengthSession: openProgressSessionReport,
            progressSummary: planModel.progressSummary, onConnectGarmin: garminModel.start
        ) {
            PlanProgressView(model: planModel, performanceSummary: recoveryModel.progressSummary,
                             onOpenToday: todayModel.hasRunWalkGuidance ? { selectedTab = .today } : nil) {
                PerformanceProgressView(model: recoveryModel, onOpenStrengthSession: openProgressSessionReport,
                                        plan: EmptyView())
            }
        }
        .navigationDestination(for: PerformanceSession.self) { session in
            performanceSession(session)
                .task { await historyModel.load() }
                .onDisappear { Task { await recoveryModel.load() } }
        }
        .navigationDestination(for: LiftProgressSettingsRoute.self) { route in
            ExerciseSettingsScreen(settings: exercisesModel.settingsEditor(for: route.exerciseID))
                .onDisappear { Task { await recoveryModel.load() } }
        }
        .background {
            HistorySessionReportPresenter(model: historyModel, isPresented: $showsProgressSessionReport)
        }
    }

    private func openProgressSessionReport(_ sessionID: UUID) {
        Task {
            if historyModel.summaries.isEmpty { await historyModel.load() }
            await historyModel.showReport(for: sessionID)
            showsProgressSessionReport = historyModel.report != nil
        }
    }

    @ViewBuilder private func performanceSession(_ session: PerformanceSession) -> some View {
        switch session {
        case let .run(run):
            HistoryRunDetail(run: historyModel.runDetail(for: run), history: historyModel)
        case let .strength(sessionID, setID):
            strengthSession(sessionID, highlightedSetID: setID)
        }
    }

    @ViewBuilder private func strengthSession(_ id: UUID, highlightedSetID: UUID? = nil) -> some View {
        if historyModel.isLoading && historyModel.session(id: id) == nil {
            ProgressView("Loading…")
        } else {
            SessionDetailView(model: historyModel, sessionID: id, highlightedSetID: highlightedSetID)
        }
    }

    private func workoutReviewDetail(_ workout: WorkoutReview) -> some View {
        NavigationStack {
            Group {
                switch workout {
                case let .strength(id):
                    strengthSession(id).task { await historyModel.load() }
                case let .run(run):
                    performanceSession(.run(run)).task { await historyModel.load() }
                case let .planned(occurrence):
                    PlannedOccurrenceDetail(
                        title: occurrence.title, date: occurrence.date,
                        detail: plannedOccurrenceDetail(occurrence)
                    )
                    .task { await planModel.load() }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { workoutReview = nil }
                }
            }
        }
    }

    private func plannedOccurrenceDetail(_ occurrence: TodayPlannedOccurrence) -> String? {
        if let detail = occurrence.detail { return detail }
        guard case let .strength(entry) = occurrence.reference else { return nil }
        return planModel.occurrenceDetail(for: entry)
    }

    private var todayTab: some View {
        TodayView(
            model: todayModel, workoutContinuation: workoutContinuation,
            onOpenTrain: openWorkout, onOpenHistory: { selectedTab = .history },
            onOpenRecovery: { selectedTab = .recovery },
            onConnectGarmin: { garminModel.start() },
            recoveryHistory: { PlanProgressView(model: planModel) }
        )
        .weatherForecast(forecastModel, onDiagnostics: { showDiagnostics(.attempt($0)) }, settings: {
            if let weatherSettings = container.makeWeatherSettingsModel() {
                WeatherSettingsView(model: weatherSettings, onDiagnostics: { showDiagnostics(.attempt($0)) })
            }
        })
        .startStrength { routine, rotationCap, startsFromRotationHistory, offerLightChoice in
            selectedTab = .train
            Task {
                await workoutModel.start(
                    routine, startsFromRotationHistory: startsFromRotationHistory, rotationCap: rotationCap,
                    offerLightChoice: offerLightChoice
                )
            }
        }
        .reviewWeekReplan {
            showsWeekReplan = true
            selectedTab = .plan
        }
        .reviewPostMarathon { selectedTab = .plan }
        .reviewCompletedSession { reference in
            switch reference {
            case let .strength(id): workoutReview = .strength(id)
            case let .run(run): workoutReview = .run(run)
            }
        }
        .reviewPlannedOccurrence { workoutReview = .planned($0) }
        .reviewRunMove { entry, day in
            suggestedRun = planModel.reviewRunMove(entry, to: day)
            selectedTab = .plan
        }
        .settingsButton(
            isPresented: $showsSettings,
            badgeCount: exercisesModel.needsMappingCount + backupModel.badgeCount + garminModel.badgeCount
        ) {
            settings
        }
    }

    private var planTab: some View {
        PlanView(
            model: planModel, suggestedRun: $suggestedRun, showsWeekReplan: $showsWeekReplan,
            assistant: { AskAIView(model: askAIModel, importer: planImportModel, chat: trainingChat) },
            progress: { recoveryProgress(section: .progress) }
        )
        .onOpenCompletedTraining { reference in
            switch reference {
            case let .strength(id): workoutReview = .strength(id)
            case let .run(run): workoutReview = .run(run)
            }
        }
    }

    private var tabs: some View {
        TabView(selection: $selectedTab) {
            Tab("Today", systemImage: "gauge.with.needle", value: AppTab.today) {
                todayTab
            }
            Tab("Train", systemImage: Symbols.strength, value: AppTab.train) {
                WorkoutView(model: workoutModel, routines: routinesModel)
            }
            Tab("History", systemImage: Symbols.history, value: AppTab.history) {
                HistoryView(model: historyModel, onOpenTrain: openWorkout)
            }
            Tab("Plan", systemImage: Symbols.plan, value: AppTab.plan) {
                planTab
            }
            Tab("Recovery", systemImage: Symbols.recovery, value: AppTab.recovery) {
                NavigationStack {
                    recoveryProgress(section: nil)
                        .task { await planModel.load() }
                }
            }
        }
    }

    var body: some View {
        PlanDocumentHost(container: container, importer: planImportModel, retryToken: $planDocumentRetryToken) {
            appContent
        }
    }

    private var appContent: some View {
        tabs
        .preferredColorScheme(appearance.colorScheme)
        .sheet(item: $workoutReview, content: workoutReviewDetail)
        .task { await container.refreshRunWeather() }
        .task {
            await backupModel.load()
            await garminModel.load()
            await backupModel.checkRestoreOffer()
            await exercisesModel.load()
            // With a backup on offer, the setup waits for the answer: a restore makes it unnecessary.
            if !backupModel.isOfferingRestore {
                await onboardingModel.presentIfNeeded()
            }
            // The first-run tour covers this version; anyone else sees what changed since their last version.
            if onboardingModel.isPresented {
                await whatsNewModel.markCurrentAsSeen()
            } else if !backupModel.isOfferingRestore {
                await whatsNewModel.checkAtLaunch()
            }
        }
        .sheet(isPresented: $whatsNewModel.isPresented, onDismiss: {
            Task { await whatsNewModel.markCurrentAsSeen() }
            planDocumentRetryToken += 1
        }) {
            WhatsNewView(model: whatsNewModel)
        }
        .fullScreenCover(isPresented: $onboardingModel.isPresented, onDismiss: openOnboardingDestination) {
            OnboardingView(
                model: onboardingModel,
                isGarminConnected: garminModel.isConnected,
                onConnectHealth: { Task { await todayModel.connectHealth() } },
                onConnectGarmin: { garminModel.start() }
            ) { destination in
                onboardingDestination = destination
            }
            // The Garmin setup over the first-run setup (the devices step opens it).
            .sheet(isPresented: garminSetupInSetup) { GarminSetupView(model: garminModel) }
        }
        // The Garmin setup from Settings or Today. One model, shown over whatever is on screen.
        .sheet(isPresented: garminSetupInApp) { GarminSetupView(model: garminModel) }
        .onChange(of: garminModel.connection?.lastSync) {
            Task { await todayModel.load() }
            if recoveryModel.hasLoaded { Task { await recoveryModel.load() } }
            Task { await container.refreshRunWeather() }
        }
        .onChange(of: garminModel.isConnected) {
            Task { await todayModel.load() }
            Task { await recoveryModel.load() }
        }
        .onChange(of: planModel.profile) {
            Task { await todayModel.load() }
        }
        .onChange(of: trainingSettingsModel.weightUnit) {
            Task { await todayModel.load() }
            Task { await recoveryModel.load() }
        }
        .onChange(of: importModel.state) {
            // New exercises from an import need muscles: refresh the badge.
            if case .done = importModel.state {
                Task { await exercisesModel.load() }
                Task { await recoveryModel.load() }
            }
        }
        .onChange(of: scenePhase) {
            if scenePhase == .background {
                workoutModel.retryDraftAccess()
                Task { await backupModel.backUpIfConfigured() }
            } else if scenePhase == .active {
                Task { await forecastModel?.load() }
                Task { await container.refreshRunWeather() }
                // The watch's workout may have reached Health since the session was saved.
                Task {
                    await container.reconcileHealthWorkouts()
                    if recoveryModel.hasLoaded { await recoveryModel.load() }
                }
            }
        }
        .alert("Restore your data?", isPresented: $backupModel.isOfferingRestore) {
            Button("Restore") {
                Task {
                    await backupModel.acceptRestoreOffer()
                    await onboardingModel.presentIfNeeded()
                }
            }
            Button("Not now", role: .cancel) {
                backupModel.declineRestoreOffer()
                Task { await onboardingModel.presentIfNeeded() }
            }
        } message: {
            if let message = backupModel.restoreOfferMessage {
                Text(message)
            }
        }
        .onChange(of: garminModel.isPresented) {
            if !garminModel.isPresented { planDocumentRetryToken += 1 }
        }
    }
    private var settings: some View {
        SettingsView(
            importModel: importModel, backupModel: backupModel, garminModel: garminModel,
            trainingModel: trainingSettingsModel, diagnosticsModel: diagnosticsModel,
            showsStrongImport: $showsStrongImport
        ) {
            NavigationLink {
                ExercisesView(model: exercisesModel)
            } label: {
                Label("Exercises", systemImage: "figure.strengthtraining.traditional")
            }
            .badge(exercisesModel.needsMappingCount)
            ModelServerSettingsLink(model: container.makeModelServerSettingsModel())
            if let bodyMassModel = container.makeBodyMassSettingsModel() {
                NavigationLink {
                    BodyMassSettingsView(model: bodyMassModel)
                } label: {
                    Label("Body-mass context", systemImage: "scalemass")
                }
            }
            if let weatherModel = container.makeWeatherSettingsModel() {
                NavigationLink {
                    WeatherSettingsView(model: weatherModel, onDiagnostics: { showDiagnostics(.attempt($0)) })
                } label: {
                    Label("Weather", systemImage: "cloud.sun")
                }
            }
            NavigationLink {
                TrainingProfileView(model: container.makeTrainingProfileModel()) {
                    Task { await todayModel.load() }
                }
            } label: {
                Label("Training profile", systemImage: "person.text.rectangle")
            }
        }
    }

    private func openOnboardingDestination() {
        guard let destination = onboardingDestination else { return }
        onboardingDestination = nil
        switch destination {
        case .train:
            selectedTab = .train
        case .importHistory:
            selectedTab = .today
            showsSettings = true
            showsStrongImport = true
        case .restoreBackup:
            selectedTab = .today
            showsSettings = true
            backupModel.requestFolderChoice()
        }
    }
}

private struct PlanDocumentHost<Content: View>: View {
    let container: AppContainer
    let importer: PlanImportModel
    @Binding var retryToken: Int
    @ViewBuilder let content: Content
    @State private var queuedURLs: [URL] = []
    @State private var isShowingPreview = false
    @State private var error: String?
    @AppStorage(PlanImportModel.clipboardBannerPreferenceKey) private var clipboardBannerEnabled = false
    @State private var clipboardBanner = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        content
            .task {
                queuedURLs.append(contentsOf: container.takePlanDocuments())
                await presentNext()
            }
            .onOpenURL { url in
                queuedURLs.append(url)
                Task { await presentNext() }
            }
            .onChange(of: retryToken) { Task { await presentNext() } }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                if UserDefaults.standard.string(forKey: PlanImportModel.pendingIntentKindKey) != nil {
                    Task { await consumeShortcutRequest() }
                    return
                }
                guard clipboardBannerEnabled else { return }
                clipboardBanner = UIPasteboard.general.string.map(PlanImportModel.isPlanText) ?? false
            }
            .overlay(alignment: .top) {
                if clipboardBanner {
                    Button("Reply ready to import") {
                        clipboardBanner = false
                        Task { await importer.readClipboard(UIPasteboard.general.string); isShowingPreview = true }
                    }
                    .buttonStyle(.borderedProminent)
                    .padding()
                }
            }
            .sheet(isPresented: $isShowingPreview, onDismiss: previewDismissed) {
                PlanImportPreviewView(model: importer)
            }
            .alert("Could not open that file.", isPresented: Binding(
                get: { error != nil }, set: { if !$0 { error = nil } }
            )) {
                Button("OK", role: .cancel) { error = nil }
            } message: { Text(error ?? "") }
            .onChange(of: importer.preview) {
                if importer.preview != nil { isShowingPreview = true }
            }
    }

    @MainActor private func consumeShortcutRequest() async {
        guard let kind = UserDefaults.standard.string(forKey: PlanImportModel.pendingIntentKindKey) else { return }
        UserDefaults.standard.removeObject(forKey: PlanImportModel.pendingIntentKindKey)
        if kind == PlanImportModel.clipboardIntentKind {
            await importer.readClipboard(UIPasteboard.general.string)
        } else if let path = UserDefaults.standard.string(forKey: PlanImportModel.pendingIntentFilePathKey) {
            UserDefaults.standard.removeObject(forKey: PlanImportModel.pendingIntentFilePathKey)
            defer { try? FileManager.default.removeItem(atPath: path) }
            if let data = try? Data(contentsOf: URL(fileURLWithPath: path)) {
                await importer.read(fileData: data)
            } else {
                importer.fileCouldNotBeOpened()
            }
        }
        isShowingPreview = true
    }

    @MainActor private func presentNext() async {
        guard !queuedURLs.isEmpty, !isShowingPreview, !importer.isShowingPreview else { return }
        let url = queuedURLs.removeFirst()
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        do {
            let values = try url.resourceValues(forKeys: [.fileSizeKey])
            guard let size = values.fileSize, size > 0, size <= PlanImportModel.maximumFileBytes else {
                error = "Choose a non-empty plan file smaller than 1 MB."
                return
            }
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            guard await importer.read(fileData: data, filenameExtension: url.pathExtension) else {
                error = "This file is not an Overreach plan. Choose a .overreach file or JSON with its format."
                return
            }
            isShowingPreview = true
        } catch {
            self.error = "Could not read this file. Try opening it again."
        }
    }

    private func previewDismissed() { Task { await presentNext() } }
}
