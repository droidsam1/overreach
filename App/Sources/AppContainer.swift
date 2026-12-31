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
    let bodyMassSource: (any BodyMassSource)?
    /// The person's Garmin account (ADR-0022). Also in `metricsSources`.
    let garmin: (any GarminAccount)?
    let weather: (any Domain.WeatherSource)?
    private let weatherCredentials: (any WeatherCredentials)?
    private let weatherSelection: (any WeatherProviderSelection)?
    private var isRefreshingRunWeather = false
    private(set) var pendingPlanDocuments: [URL] = []

    private var runWeather: GarminRunWeather? {
        guard let weather, let tracks = garmin as? any RunningTrackSource else { return nil }
        return GarminRunWeather(weather: weather, tracks: tracks)
    }
    private let recordedStrength: (any RecordedStrengthSource)?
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
            bodyMass: bodyMassSource,
            activityMatchChoices: readActivityMatchChoices,
            appVersion: Self.appVersion, balanceDismissals: muscleBalanceDismissals
        )
    }

    func makeTodayModel() -> TodayModel {
        TodayModel(
            sources: metricsSources, activity: activitySources,
            checkIns: checkIns, backup: backup, garmin: garmin, profiles: profiles, workouts: workouts,
            exercises: exercises, recordedStrength: historyRecordedStrength, routines: routines,
            progression: progression, cycle: cycleSource, bodyMass: bodyMassSource,
            activityMatchChoices: readActivityMatchChoices,
            companionAnswers: dogWalkAnswers, dogRunAnswers: dogRunAnswers,
            profileQuestions: profileQuestions, sectionHints: sectionHints,
            dismissedRunOfferDay: UserDefaults.standard.data(forKey: Self.dismissedRunOfferDayKey).flatMap {
                try? JSONDecoder().decode(CalendarDay.self, from: $0)
            },
            saveDismissedRunOfferDay: { day in
                if let data = try? JSONEncoder().encode(day) {
                    UserDefaults.standard.set(data, forKey: Self.dismissedRunOfferDayKey)
                }
            },
            dismissedRotationDay: UserDefaults.standard.data(forKey: Self.dismissedRotationDayKey).flatMap {
                try? JSONDecoder().decode(CalendarDay.self, from: $0)
            },
            saveDismissedRotationDay: { day in
                if let data = try? JSONEncoder().encode(day) {
                    UserDefaults.standard.set(data, forKey: Self.dismissedRotationDayKey)
                }
            },
            dismissedSourceWarningSignature: Self.dismissedSourceWarningSignature,
            saveDismissedSourceWarningSignature: { signature in
                UserDefaults.standard.set(signature, forKey: "today.sourceWarning.dismissedSignature")
            },
            rotationFeedback: rotationFeedback, diagnostics: diagnostics
        )
    }

    /// Last day the run offer got "Not today" (#264). Per device, not in backups, reports or the profile.
    private static let dismissedRunOfferDayKey = "today.runOffer.dismissedDay"

    private static let dismissedRotationDayKey = "today.rotation.dismissedDay"
    private static var dismissedSourceWarningSignature: String? {
        UserDefaults.standard.string(forKey: "today.sourceWarning.dismissedSignature")
    }

    private let rotationFeedback: RotationFeedback = {
        let defaults = UserDefaults.standard
        let key = "today.rotationFeedback"
        let state = defaults.data(forKey: key).flatMap {
            try? JSONDecoder().decode(RotationFeedback.State.self, from: $0)
        }
        return RotationFeedback(state ?? RotationFeedback.State()) { state in
            if let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: key) }
        }
    }()

    private static let profileQuestionsKey = "today.profileQuestions"

    /// Which profile questions Today already asked or put off (ADR-0041). Per device, not in backups.
    private let profileQuestions: ProfileQuestionLog = {
        let state = UserDefaults.standard.data(forKey: AppContainer.profileQuestionsKey).flatMap {
            try? JSONDecoder().decode(ProfileQuestionLog.State.self, from: $0)
        } ?? ProfileQuestionLog.State()
        return ProfileQuestionLog(state) { state in
            if let data = try? JSONEncoder().encode(state) {
                UserDefaults.standard.set(data, forKey: AppContainer.profileQuestionsKey)
            }
        }
    }()

    private static let sectionHintsKey = "sectionHints"

    private let sectionHints: SectionHints = {
        let defaults = UserDefaults.standard
        let key = AppContainer.sectionHintsKey
        let state = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(SectionHints.State.self, from: $0) }
        return SectionHints(state ?? SectionHints.State()) { state in
            if let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: key) }
        }
    }()

    private static let dogWalkAnswersKey = "today.dogWalkAnswers"

    private let dogWalkAnswers: DogWalkAnswers = {
        let answers = UserDefaults.standard.data(forKey: AppContainer.dogWalkAnswersKey).flatMap {
            try? JSONDecoder().decode([WalkCompanionAnswer].self, from: $0)
        } ?? []
        return DogWalkAnswers(answers) { answers in
            if let data = try? JSONEncoder().encode(answers) {
                UserDefaults.standard.set(data, forKey: AppContainer.dogWalkAnswersKey)
            }
        }
    }()

    private static let dogRunAnswersKey = "history.dogRunAnswers"

    private let dogRunAnswers: DogRunAnswers = {
        let answers = UserDefaults.standard.data(forKey: AppContainer.dogRunAnswersKey).flatMap {
            try? JSONDecoder().decode([DogRunAnswers.Key: Bool].self, from: $0)
        } ?? [:]
        return DogRunAnswers(answers) { answers in
            if let data = try? JSONEncoder().encode(answers) {
                UserDefaults.standard.set(data, forKey: AppContainer.dogRunAnswersKey)
            }
        }
    }()

    func makeRecoveryProgressModel() -> RecoveryProgressModel {
        let trackSource = garmin as? any RunningTrackSource
        let pulseKey = "trends.garminPulseSensors"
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
            routines: routines, progression: progression, cycle: cycleSource, sectionHints: sectionHints,
            runChoices: { self.readActivityMatchChoices().runs },
            runningTrack: { await trackSource?.runningTrack(for: $0) },
            runWeather: { run in await runWeather?.weather(for: run) },
            cachedRunWeather: { run in await runWeather?.cachedWeather(for: run) },
            readEnvironmentalAssessments: readAssessments, saveEnvironmentalAssessments: saveAssessments,
            pulseSensors: defaults.dictionary(forKey: pulseKey) as? [String: String] ?? [:],
            savePulseSensors: { defaults.set($0, forKey: pulseKey) },
            balanceDismissals: muscleBalanceDismissals,
            sleepOpportunity: sleepOpportunityModel, diagnostics: diagnostics
        )
    }

    nonisolated private static let runEnvironmentalAssessmentsKey = "trends.runEnvironmentalAssessments.v1"

    private func makeSleepOpportunityModel() -> SleepOpportunityModel {
        let key = "trends.sleepOpportunity"
        let defaults = Self.isUITesting ? UserDefaults(suiteName: Self.uiTestingSuite) ?? .standard : .standard
        let saved = defaults.data(forKey: key).flatMap {
            try? JSONDecoder().decode(SleepOpportunityModel.StoredWeek.self, from: $0)
        }
        return SleepOpportunityModel(storedWeek: saved) { state in
            if let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: key) }
        }
    }

    func makeWorkoutModel() -> WorkoutModel {
        WorkoutModel(
            workouts: Self.equipmentUITestWorkouts() ?? workouts, exercises: exercises,
            progression: progression, backup: backup, health: health, restAlerts: restAlerts,
            profiles: profiles, draftStore: workoutDraftStore, routines: routines, diagnostics: diagnostics
        )
    }

    func makeRoutinesModel() -> RoutinesModel {
        // The plan follow-up reads the same recovery assessment as Today (ADR-0035).
        let training = TrainingRecordLoader(
            sources: metricsSources, activity: activitySources, checkIns: checkIns, workouts: workouts,
            exercises: exercises, recordedStrength: historyRecordedStrength, routines: routines,
            progression: progression, cycle: cycleSource
        )
        return RoutinesModel(
            routines: routines, exercises: exercises, backup: backup, profiles: profiles, workouts: workouts,
            checkIns: checkIns, training: training, diagnostics: diagnostics
        )
    }

    private static let runChoicesKey = "history.runMatchChoices"
    private static let strengthChoicesKey = "history.strengthMatchChoices"

    private func readActivityMatchChoices() -> ActivityMatchChoices {
        let defaults = UserDefaults.standard
        let choices = defaults.data(forKey: Self.runChoicesKey).flatMap {
            try? JSONDecoder().decode([RunMatchPair: RunMatchChoice].self, from: $0)
        } ?? [:]
        let strengthChoices = defaults.data(forKey: Self.strengthChoicesKey).flatMap {
            try? JSONDecoder().decode([StrengthMatchPair: StrengthMatchChoice].self, from: $0)
        } ?? [:]
        return ActivityMatchChoices(runs: choices, strength: strengthChoices)
    }

    func makeHistoryModel() -> HistoryModel {
        let choices = readActivityMatchChoices()
        let runWeather = self.runWeather
        let weather = self.weather
        let defaults = UserDefaults.standard
        return HistoryModel(
            workouts: workouts, exercises: exercises, routines: routines, backup: backup, health: health,
            profiles: profiles, progression: progression, runSources: metricsSources,
            runWeather: { run in await runWeather?.weather(for: run) },
            weatherProvider: { await weather?.provider() ?? .openWeatherOneCall },
            recordedStrength: historyRecordedStrength, activitySources: activitySources,
            companionAnswers: dogWalkAnswers,
            dogRunAnswers: dogRunAnswers,
            runChoices: choices.runs,
            saveRunChoices: { choices in
                if let data = try? JSONEncoder().encode(choices) {
                    defaults.set(data, forKey: Self.runChoicesKey)
                }
            },
            strengthChoices: choices.strength,
            saveStrengthChoices: { choices in
                if let data = try? JSONEncoder().encode(choices) {
                    defaults.set(data, forKey: Self.strengthChoicesKey)
                }
            },
            diagnostics: diagnostics
        )
    }

    private var muscleBalanceDismissals: MuscleBalanceDismissals {
        let key = "muscleBalance.dismissedFindings"
        let defaults = Self.isUITesting ? UserDefaults(suiteName: Self.uiTestingSuite) ?? .standard : .standard
        return MuscleBalanceDismissals(
            read: { scope in
                let scopes = defaults.dictionary(forKey: key) as? [String: [String]]
                return Set(scopes?[scope] ?? [])
            },
            save: { scope, ids in
                var scopes = defaults.dictionary(forKey: key) as? [String: [String]] ?? [:]
                scopes[scope] = ids.sorted()
                defaults.set(scopes, forKey: key)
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
                progression: nil, cycle: cycleSource
            ),
            runTemperature: { run in await runWeather?.weather(for: run)?.temperatureCelsius },
            runEnvironmentalAssessment: { run in
                guard let weather = await runWeather?.weather(for: run) else { return nil }
                return RunEnvironmentalAssessment(weather: weather)
            },
            runningTrack: { [trackSource] in await trackSource?.runningTrack(for: $0) },
            diagnostics: diagnostics
        )
    }
    func makeExercisesModel() -> ExercisesModel {
        ExercisesModel(
            workouts: workouts, exercises: exercises, progression: progression, routines: routines, backup: backup,
            profiles: profiles, diagnostics: diagnostics)
    }

    func makeWhatsNewModel() -> WhatsNewModel {
        WhatsNewModel(status: onboardingStatus, workouts: workouts, currentVersion: Self.appVersion)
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
