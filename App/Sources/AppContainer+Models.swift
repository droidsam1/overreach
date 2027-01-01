import Domain
import ExercisesPresentation
import OnboardingPresentation
import TrainingServices
import TrendsPresentation

extension AppContainer {
    /// Recovery's cycle screen. `cycleSource` already merges the log with Apple Health.
    func makeCycleModel() -> CycleModel? {
        cycleSource.map {
            CycleModel(
                cycle: $0, logs: cycleLogs, profiles: profiles, weather: weather,
                weatherArea: { Self.storedWeatherArea() }, patterns: makeCyclePatternsTraining()
            )
        }
    }

    private func makeCyclePatternsTraining() -> CyclePatternsModel.Training {
        let runWeather = self.runWeather
        return CyclePatternsModel.Training(
            loader: TrainingRecordLoader(
                sources: metricsSources, activity: activitySources, checkIns: checkIns, workouts: workouts,
                exercises: exercises, recordedStrength: recordedStrength, routines: routines,
                progression: progression, cycle: cycleSource, cycleLogs: cycleLogs
            ),
            runChoices: { self.readActivityMatchChoices().runs },
            cachedRunWeather: { run in await runWeather?.cachedWeather(for: run) }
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
}
