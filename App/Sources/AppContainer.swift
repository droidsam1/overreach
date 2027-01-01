import Analytics
import AssistantPresentation
import Domain
import ExercisesPresentation
import FeatureHistory
import FeaturePlan
import FeatureSettings
import FeatureToday
import FeatureWorkout
import Foundation
import GarminSource
import HealthKitSource
import HistoryPresentation
import LocalAlerts
import Observation
import OnboardingPresentation
import Persistence
import PlanPresentation
import PresentationKit
import SettingsPresentation
import TodayPresentation
import TrainingServices
import TrendsPresentation
import WeatherSource
import WorkoutPresentation

/// Composition root: the only place that knows the concrete implementations (ADR-0002).
/// Features receive `Domain` protocols from here and never construct their own dependencies.
@MainActor
@Observable
final class AppContainer {
    let workouts: any WorkoutRepository
    private let workoutDraftStore: (any WorkoutDraftStore)?
    let exercises: any ExerciseRepository
    let checkIns: any CheckInRepository
    let progression: any ProgressionSettingsRepository
    let profiles: any ProfileRepository
    let routines: any RoutineRepository
    let importer: any TrainingHistoryImporter
    let backup: any BackupService
    let restAlerts: any RestAlertScheduler
    let health: any HealthWorkoutWriter
    let onboardingStatus: any OnboardingStatusStore
    /// Operation boundaries record here; nothing else logs (ADR-0076).
    let diagnostics: any DiagnosticJournal
    /// In priority order: when two sources report the same value, the first wins.
    let metricsSources: [any MetricsSource]
    /// Walks for Today (ADR-0010): Garmin's walking activities and Apple Health's walks, each walk once.
    let activitySources: [any ActivitySource]
    /// Apple Health merged with the cycle log, for phase-aware baselines (ADR-0009).
    let cycleSource: (any CycleSource)?
    let cycleLogs: any CycleLogRepository
    let bodyMassSource: (any BodyMassSource)?
    /// The person's Garmin account (ADR-0022). Also in `metricsSources`.
    let garmin: (any GarminAccount)?
    let weather: (any Domain.WeatherSource)?
    private let weatherCredentials: (any WeatherCredentials)?
    private let weatherSelection: (any WeatherProviderSelection)?
    private var isRefreshingRunWeather = false
    private(set) var pendingPlanDocuments: [URL] = []

    var runWeather: GarminRunWeather? {
        guard let weather, let tracks = garmin as? any RunningTrackSource else { return nil }
        return GarminRunWeather(weather: weather, tracks: tracks)
    }
    let recordedStrength: (any RecordedStrengthSource)?
    private let historyRecordedStrength: (any RecordedStrengthSource)?
    @ObservationIgnored private lazy var sleepOpportunityModel = makeSleepOpportunityModel()

    init(
        workouts: any WorkoutRepository,
        exercises: any ExerciseRepository,
        checkIns: any CheckInRepository,
        progression: any ProgressionSettingsRepository,
        profiles: any ProfileRepository,
        routines: any RoutineRepository, cycleLogs: any CycleLogRepository,
        importer: any TrainingHistoryImporter = StrongHistoryImporter(),
        backupDestination: any BackupDestination = FolderBackupDestination(),
        workoutDraftStore: (any WorkoutDraftStore)? = nil,
        restAlerts: any RestAlertScheduler = LocalRestAlerts(),
        health: any HealthWorkoutWriter = HealthKitWorkoutWriter(),
        onboardingStatus: any OnboardingStatusStore = DefaultsOnboardingStatus(),
        metricsSources: [any MetricsSource],
        activitySources: [any ActivitySource] = [],
        cycleSource: (any CycleSource)? = nil,
        bodyMassSource: (any BodyMassSource)? = nil,
        garmin: (any GarminAccount)? = nil,
        weather: (any Domain.WeatherSource)? = nil,
        weatherCredentials: (any WeatherCredentials)? = nil,
        weatherSelection: (any WeatherProviderSelection)? = nil,
        recordedStrength: (any RecordedStrengthSource)? = nil,
        historyRecordedStrength: (any RecordedStrengthSource)? = nil,
        diagnostics: any DiagnosticJournal = DiscardingDiagnosticJournal()
    ) {
        self.workouts = workouts
        self.workoutDraftStore = workoutDraftStore
        self.exercises = exercises
        self.checkIns = checkIns
        self.progression = progression
        self.profiles = profiles
        self.routines = routines
        self.importer = importer
        self.restAlerts = restAlerts
        self.health = health
        self.onboardingStatus = onboardingStatus
        self.diagnostics = diagnostics
        self.backup = RepositoryBackupService(
            workouts: workouts, exercises: exercises, checkIns: checkIns, profiles: profiles, progression: progression,
            routines: routines, cycleLogs: cycleLogs, destination: backupDestination, appVersion: Self.appVersion,
            garmin: garmin as? any GarminBackupStore
        )
        self.metricsSources = metricsSources
        self.activitySources = activitySources
        self.cycleSource = LoggedCycleSource(health: cycleSource, logs: cycleLogs)
        self.cycleLogs = cycleLogs
        self.bodyMassSource = bodyMassSource
        self.garmin = garmin
        self.weather = weather
        self.weatherCredentials = weatherCredentials
        self.weatherSelection = weatherSelection
        self.recordedStrength = recordedStrength
        self.historyRecordedStrength = historyRecordedStrength ?? recordedStrength
    }

    /// Production wiring: SwiftData on disk (ADR-0004). If the store cannot be opened, the app still runs on an
    /// in-memory store instead of crashing, and nothing is saved.
    static func live() -> AppContainer {
        let diagnostics = liveDiagnostics()
        let healthKit = HealthKitMetricsSource(diagnostics: diagnostics)
        let healthWriter = HealthKitWorkoutWriter(diagnostics: diagnostics)
        let garmin = GarminConnect.makeService(diagnostics: diagnostics)
        let weather = WeatherSetup.make(diagnostics: diagnostics)
        let sources: [any MetricsSource] = [garmin, healthKit]
        // Combine Garmin and other apps' strength workouts once each.
        let strengthSources: [any RecordedStrengthSource] = [garmin, healthWriter]
        let recordedStrength = CombinedRecordedStrengthSource(strengthSources)
        let historyRecordedStrength = CombinedRecordedStrengthSource(strengthSources, preserveOriginals: true)
        do {
            let store = SwiftDataStore.make(container: try PersistenceContainer.make())
            return AppContainer(
                workouts: store, exercises: store, checkIns: store, progression: store, profiles: store,
                routines: store, cycleLogs: store, workoutDraftStore: FileWorkoutDraftStore(),
                health: healthWriter, metricsSources: sources, activitySources: [garmin, healthKit],
                cycleSource: healthKit, bodyMassSource: healthKit, garmin: garmin, weather: weather.source,
                weatherCredentials: weather.credentials, weatherSelection: weather.selection,
                recordedStrength: recordedStrength, historyRecordedStrength: historyRecordedStrength,
                diagnostics: diagnostics
            )
        } catch {
            let store = InMemoryStore(exercises: ExerciseCatalog.builtIn)
            return AppContainer(
                workouts: store, exercises: store, checkIns: store, progression: store, profiles: store,
                routines: store, cycleLogs: store,
                health: healthWriter, metricsSources: sources, activitySources: [garmin, healthKit],
                cycleSource: healthKit, bodyMassSource: healthKit, garmin: garmin, weather: weather.source,
                weatherCredentials: weather.credentials, weatherSelection: weather.selection,
                recordedStrength: recordedStrength, historyRecordedStrength: historyRecordedStrength,
                diagnostics: diagnostics
            )
        }
    }

    static var appVersion: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    /// Removes the app's Health copy of recent sessions that a watch app (e.g. Garmin Connect) also wrote there, once
    /// it has synced (ADR-0023). Best effort; runs at launch and when the app comes back to the foreground.
    func reconcileHealthWorkouts() async {
        let end = Date()
        let start = end.addingTimeInterval(-14 * 86_400)
        guard let sessions = try? await workouts.sessions(from: start, to: end) else { return }
        await health.reconcile(sessions)
    }

    // MARK: Feature factories

    func makePlanImportModel() -> PlanImportModel {
        let model = PlanImportModel(
            exercises: exercises, routines: routines, progression: progression, profiles: profiles,
            runSources: metricsSources, backup: backup, diagnostics: diagnostics
        )
        if Self.isUITesting, CommandLine.arguments.contains("-ui-testing-ai-import") {
            Task { await model.read(pasted: [Self.visualBaselineReply]) }
        }
        return model
    }

    func enqueuePlanDocument(_ url: URL) { pendingPlanDocuments.append(url) }

    func takePlanDocument() -> URL? {
        pendingPlanDocuments.isEmpty ? nil : pendingPlanDocuments.removeFirst()
    }

    func makeAskAIModel() -> AskAIModel {
        AskAIModel(
            workouts: workouts, exercises: exercises, progression: progression, profiles: profiles,
            routines: routines, checkIns: checkIns, sources: metricsSources,
            recordedStrength: historyRecordedStrength, activity: activitySources, cycle: cycleSource,
            cycleLogs: cycleLogs, bodyMass: bodyMassSource,
            activityMatchChoices: readActivityMatchChoices,
            appVersion: Self.appVersion, balanceDismissals: muscleBalanceDismissals
        )
    }

    func makeTodayModel() -> TodayModel {
        let signature = DeviceChoiceStore<String>(key: "today.sourceWarning.dismissedSignature", format: .defaults)
        return TodayModel(
            sources: metricsSources, activity: activitySources,
            checkIns: checkIns, backup: backup, garmin: garmin, profiles: profiles, workouts: workouts,
            exercises: exercises, recordedStrength: historyRecordedStrength, routines: routines,
            progression: progression, cycle: cycleSource, cycleLogs: cycleLogs, bodyMass: bodyMassSource,
            activityMatchChoices: readActivityMatchChoices,
            companionAnswers: dogWalkAnswers, dogRunAnswers: dogRunAnswers,
            profileQuestions: profileQuestions, sectionHints: sectionHints,
            dismissedRunOfferDay: DeviceChoiceStore<CalendarDay>(key: Self.dismissedRunOfferDayKey).read(),
            saveDismissedRunOfferDay: { DeviceChoiceStore<CalendarDay>(key: Self.dismissedRunOfferDayKey).save($0) },
            dismissedRotationDay: DeviceChoiceStore<CalendarDay>(key: Self.dismissedRotationDayKey).read(),
            saveDismissedRotationDay: { DeviceChoiceStore<CalendarDay>(key: Self.dismissedRotationDayKey).save($0) },
            dismissedSourceWarningSignature: signature.read(),
            saveDismissedSourceWarningSignature: { value in
                if let value { signature.save(value) } else { signature.remove() }
            },
            rotationFeedback: rotationFeedback, diagnostics: diagnostics
        )
    }

    /// Last day the run offer got "Not today" (#264). Per device, not in backups, reports or the profile.
    private static let dismissedRunOfferDayKey = "today.runOffer.dismissedDay"

    private static let dismissedRotationDayKey = "today.rotation.dismissedDay"
    private let rotationFeedback: RotationFeedback = {
        let store = DeviceChoiceStore<RotationFeedback.State>(key: "today.rotationFeedback")
        return RotationFeedback(store.read() ?? RotationFeedback.State()) { store.save($0) }
    }()

    private let profileQuestions: ProfileQuestionLog = {
        let store = DeviceChoiceStore<ProfileQuestionLog.State>(key: "today.profileQuestions")
        return ProfileQuestionLog(store.read() ?? ProfileQuestionLog.State()) { store.save($0) }
    }()

    private let sectionHints: SectionHints = {
        let store = DeviceChoiceStore<SectionHints.State>(key: "sectionHints")
        return SectionHints(store.read() ?? SectionHints.State()) { store.save($0) }
    }()

    private let dogWalkAnswers: DogWalkAnswers = {
        let store = DeviceChoiceStore<[WalkCompanionAnswer]>(key: "today.dogWalkAnswers")
        return DogWalkAnswers(store.read() ?? []) { store.save($0) }
    }()

    private let dogRunAnswers: DogRunAnswers = {
        let store = DeviceChoiceStore<[DogRunAnswers.Key: Bool]>(key: "history.dogRunAnswers")
        return DogRunAnswers(store.read() ?? [:]) { store.save($0) }
    }()

    func makeRecoveryProgressModel() -> RecoveryProgressModel {
        let trackSource = garmin as? any RunningTrackSource
        let pulseStore = DeviceChoiceStore<[String: String]>(key: "trends.garminPulseSensors", format: .defaults)
        let defaults = UserDefaults.standard
        let environmentalAssessments = EnvironmentalAssessmentStore(
            defaults: defaults, key: Self.runEnvironmentalAssessmentsKey
        )
        let runWeather = self.runWeather
        let readAssessments: @Sendable () -> [String: RunEnvironmentalAssessment] = {
            environmentalAssessments.read()
        }
        let saveAssessments: @Sendable ([String: RunEnvironmentalAssessment]) -> Void = { assessments in
            environmentalAssessments.save(assessments)
        }
        return RecoveryProgressModel(
            sources: metricsSources, activity: activitySources, checkIns: checkIns, garmin: garmin,
            profiles: profiles, workouts: workouts, exercises: exercises, recordedStrength: recordedStrength,
            routines: routines, progression: progression, cycle: cycleSource, cycleLogs: cycleLogs,
            sectionHints: sectionHints, runChoices: { self.readActivityMatchChoices().runs },
            runningTrack: { await trackSource?.runningTrack(for: $0) },
            runWeather: { run in await runWeather?.weather(for: run) },
            cachedRunWeather: { run in await runWeather?.cachedWeather(for: run) },
            readEnvironmentalAssessments: readAssessments, saveEnvironmentalAssessments: saveAssessments,
            pulseSensors: pulseStore.read() ?? [:],
            savePulseSensors: { pulseStore.save($0) },
            balanceDismissals: muscleBalanceDismissals,
            sleepOpportunity: sleepOpportunityModel, diagnostics: diagnostics
        )
    }

    nonisolated private static let runEnvironmentalAssessmentsKey = "trends.runEnvironmentalAssessments.v1"

    private func makeSleepOpportunityModel() -> SleepOpportunityModel {
        let key = "trends.sleepOpportunity"
        let defaults = Self.isUITesting ? UserDefaults(suiteName: Self.uiTestingSuite) ?? .standard : .standard
        let store = DeviceChoiceStore<SleepOpportunityModel.StoredWeek>(defaults: defaults, key: key)
        return SleepOpportunityModel(storedWeek: store.read()) { store.save($0) }
    }

    func makeWorkoutModel() -> WorkoutModel {
        WorkoutModel(
            workouts: Self.equipmentUITestWorkouts() ?? workouts, exercises: exercises,
            progression: progression, backup: backup, health: health, restAlerts: restAlerts, profiles: profiles,
            draftStore: workoutDraftStore, routines: routines, diagnostics: diagnostics, cycleLogs: cycleLogs
        )
    }

    func makeRoutinesModel() -> RoutinesModel {
        // The plan follow-up reads the same recovery assessment as Today (ADR-0035).
        let training = TrainingRecordLoader(
            sources: metricsSources, activity: activitySources, checkIns: checkIns, workouts: workouts,
            exercises: exercises, recordedStrength: historyRecordedStrength, routines: routines,
            progression: progression, cycle: cycleSource, cycleLogs: cycleLogs
        )
        return RoutinesModel(
            routines: routines, exercises: exercises, backup: backup, profiles: profiles, workouts: workouts,
            checkIns: checkIns, training: training, diagnostics: diagnostics
        )
    }

    private static let runChoicesKey = "history.runMatchChoices"
    private static let strengthChoicesKey = "history.strengthMatchChoices"

    func readActivityMatchChoices() -> ActivityMatchChoices {
        let runs = DeviceChoiceStore<[RunMatchPair: RunMatchChoice]>(key: Self.runChoicesKey)
        let strength = DeviceChoiceStore<[StrengthMatchPair: StrengthMatchChoice]>(key: Self.strengthChoicesKey)
        return ActivityMatchChoices(runs: runs.read() ?? [:], strength: strength.read() ?? [:])
    }

    func makeHistoryModel() -> HistoryModel {
        let choices = readActivityMatchChoices()
        let runWeather = self.runWeather
        let weather = self.weather
        return HistoryModel(
            workouts: workouts, exercises: exercises, routines: routines, backup: backup, health: health,
            profiles: profiles, progression: progression, cycleLogs: cycleLogs, runSources: metricsSources,
            runWeather: { run in await runWeather?.weather(for: run) },
            weatherProvider: { await weather?.provider() ?? .openWeatherOneCall },
            recordedStrength: historyRecordedStrength, activitySources: activitySources,
            companionAnswers: dogWalkAnswers,
            dogRunAnswers: dogRunAnswers,
            runChoices: choices.runs,
            saveRunChoices: { DeviceChoiceStore<[RunMatchPair: RunMatchChoice]>(key: Self.runChoicesKey).save($0) },
            strengthChoices: choices.strength,
            saveStrengthChoices: {
                DeviceChoiceStore<[StrengthMatchPair: StrengthMatchChoice]>(key: Self.strengthChoicesKey).save($0)
            },
            diagnostics: diagnostics
        )
    }

    private var muscleBalanceDismissals: MuscleBalanceDismissals {
        let key = "muscleBalance.dismissedFindings"
        let defaults = Self.isUITesting ? UserDefaults(suiteName: Self.uiTestingSuite) ?? .standard : .standard
        let store = DeviceChoiceStore<[String: [String]]>(defaults: defaults, key: key, format: .defaults)
        return MuscleBalanceDismissals(
            read: { scope in Set(store.read()?[scope] ?? []) },
            save: { scope, ids in
                var scopes = store.read() ?? [:]
                scopes[scope] = ids.sorted()
                store.save(scopes)
            }
        )
    }

    func makePlanModel() -> PlanModel {
        let runWeather = self.runWeather
        let trackSource = garmin as? any RunningTrackSource
        return PlanModel(
            profiles: profiles, workouts: workouts, exercises: exercises, progression: progression,
            routines: routines, runSources: metricsSources, recordedStrength: recordedStrength,
            activityMatchChoices: readActivityMatchChoices,
            balanceDismissals: muscleBalanceDismissals,
            weekReplanLoader: TrainingRecordLoader(
                sources: metricsSources, activity: [], checkIns: checkIns,
                workouts: nil, exercises: nil, recordedStrength: nil, routines: nil,
                progression: nil, cycle: cycleSource, cycleLogs: cycleLogs
            ), adherenceCheckIns: checkIns,
            runTemperature: { run in await runWeather?.weather(for: run)?.temperatureCelsius },
            runEnvironmentalAssessment: { run in
                guard let weather = await runWeather?.weather(for: run) else { return nil }
                return RunEnvironmentalAssessment(weather: weather)
            },
            runningTrack: { [trackSource] in await trackSource?.runningTrack(for: $0) },
            diagnostics: diagnostics
        )
    }
    func makeOnboardingModel() -> OnboardingModel {
        OnboardingModel(profiles: profiles, workouts: workouts, status: onboardingStatus)
    }

    func makeTrainingProfileModel() -> TrainingProfileModel {
        TrainingProfileModel(profiles: profiles)
    }

    func makeTrainingSettingsModel() -> TrainingSettingsModel {
        TrainingSettingsModel(profiles: profiles)
    }

    func makeBodyMassSettingsModel() -> BodyMassSettingsModel? {
        bodyMassSource.map { BodyMassSettingsModel(profiles: profiles, source: $0) }
    }

    func makeWeatherSettingsModel() -> WeatherSettingsModel? {
        weatherCredentials.map { WeatherSettingsModel(credentials: $0, selection: weatherSelection) }
    }

    func refreshRunWeather() async {
        guard !isRefreshingRunWeather, let runWeather, let garmin = garmin as? any MetricsSource else { return }
        isRefreshingRunWeather = true
        defer { isRefreshingRunWeather = false }
        guard await runWeather.weather.isConfigured() else { return }
        let end = Date()
        let start = end.addingTimeInterval(-14 * 86_400)
        guard let runs = try? await garmin.runs(from: start, to: end) else { return }
        let recentOutdoor = runs.filter { $0.kind == .training || $0.kind == .race }
            .sorted { $0.startedAt > $1.startedAt }
        for run in recentOutdoor.prefix(16) {
            guard !Task.isCancelled else { return }
            _ = await runWeather.weather(for: run)
        }
    }

    func makeGarminSetupModel() -> GarminSetupModel {
        GarminSetupModel(account: garmin ?? NoGarminAccount(), reminders: LocalReminders())
    }

    func makeBackupModel() -> BackupModel {
        BackupModel(service: backup)
    }

    func makeImportModel() -> ImportModel {
        ImportModel(importer: importer, workouts: workouts, exercises: exercises, profiles: profiles)
    }
}
