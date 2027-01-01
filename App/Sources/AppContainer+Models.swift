import Domain
import ExercisesPresentation
import OnboardingPresentation
import TrendsPresentation

extension AppContainer {
    /// Recovery's cycle screen. `cycleSource` already merges the log with Apple Health.
    func makeCycleModel() -> CycleModel? {
        cycleSource.map {
            CycleModel(
                cycle: $0, logs: cycleLogs, profiles: profiles, weather: weather,
                weatherArea: { Self.storedWeatherArea() }
            )
        }
    }

    func makeExercisesModel() -> ExercisesModel {
        ExercisesModel(
            workouts: workouts, exercises: exercises, progression: progression, routines: routines, backup: backup,
            profiles: profiles, diagnostics: diagnostics)
    }

    func makeWhatsNewModel() -> WhatsNewModel {
        WhatsNewModel(status: onboardingStatus, workouts: workouts, currentVersion: Self.appVersion)
    }
}
