import Domain
import Foundation
import PresentationKit
import Testing
import TrendsPresentation

/// Which runs and records take part, and what the card says about the ones that do not.
extension RecoveryObservationsTests {
    @Test func aPoorNightIsNotAReasonToLeaveARunOut() async {
        var history = ObservationHistory.running(calendar: calendar)
        history.checkIns = history.checkIns.map { CheckIn(day: $0.day, deviationCause: .poorNight) }
        let model = model(ObservationStore(history))
        await model.load(now: now)
        #expect(lines(model, "running").count == 3)
    }

    @Test(arguments: [CheckIn.Context.Question.symptoms, .runningPain, .fatigue])
    func aYesToACheckInQuestionLeavesTheRunOut(question: CheckIn.Context.Question) async {
        var history = ObservationHistory.running(calendar: calendar)
        history.checkIns[4] = CheckIn(
            day: history.checkIns[4].day, context: .init(question: question, answer: .yes)
        )
        let model = model(ObservationStore(history))
        await model.load(now: now)
        #expect(lines(model, "running").contains { $0.hasPrefix("Runs ruled out by that day's check-in") })
    }

    @Test(arguments: [true, false])
    func aRunWithReportedPainIsLeftOut(planned: Bool) async {
        var history = ObservationHistory.running(calendar: calendar, clusters: 5)
        var report = RunPainReport(history.runs[4])
        report.answer(during: 2, after: 0, settledByMorning: true)
        history.painReports = planned ? [] : [report]
        history.completions = planned ? [report] : []
        let model = model(ObservationStore(history))
        await model.load(now: now)
        #expect(lines(model, "running").contains("Runs with reported pain: 1."))
    }

    /// The store keeps only the newest answers, so later ones can push a painful run's answer out.
    @Test func runsOlderThanTheFullPainStoreAreNotCompared() async {
        var history = ObservationHistory.running(calendar: calendar)
        var painful = RunPainReport(history.runs[4])
        painful.answer(during: 6, after: 6, settledByMorning: false)
        let later = (0...RunPainReport.keptCount).map { index in
            var report = RunPainReport(
                activityID: "later\(index)", source: .appleHealth,
                startedAt: date(7, 1).addingTimeInterval(Double(index) * 86_400), durationSeconds: 1_800
            )
            report.answer(during: 0, after: 0, settledByMorning: nil)
            return report
        }
        history.painReports = [painful] + later
        let model = model(ObservationStore(history))
        await model.load(now: date(9, 30))
        let shown = lines(model, "running")
        #expect(shown.first == "Not shown: 0 earlier and 0 recent matched pairs. At least 12 and 6 are needed.")
        #expect(shown.contains { $0.hasPrefix("Runs older than the oldest stored pain answer, so pain is unknown:") })
    }

    @Test func aMarkedTimeTrialIsLeftOut() async {
        var history = ObservationHistory.running(calendar: calendar, clusters: 5)
        history.timeTrials = [RunMark(history.runs[4])]
        let model = model(ObservationStore(history))
        await model.load(now: now)
        #expect(lines(model, "running").contains("Races, time trials and other kinds of run: 1."))
    }

    @Test func nightsThatCannotBeUsedAreNamedForWhatTheyAre() async {
        var history = ObservationHistory.running(calendar: calendar, clusters: 5)
        history.metrics[4].sleepSeconds = 20 * 3_600
        var other = DailyMetrics(day: history.metrics[6].day, sources: [.garmin])
        other.sleepSeconds = history.metrics[6].sleepSeconds
        other.sleepEnd = history.metrics[6].sleepEnd
        history.metrics[6] = other
        let model = model(ObservationStore(history))
        await model.load(now: now)
        let shown = lines(model, "running")
        #expect(shown.contains("Runs after a night with an implausible sleep duration: 1."))
        #expect(shown.contains("Runs after a night recorded by another source, which is not mixed in: 1."))
        #expect(!shown.contains { $0.hasPrefix("Runs after 6 to 7 hours") })
    }

    @Test func importedStrengthCountsAsHistory() async {
        let recording = RecordedStrengthActivity(
            id: "watch", source: .garmin, startedAt: date(6, 1), durationSeconds: 3_600
        )
        let model = RecoveryProgressModel(
            sources: [ObservationStore(ObservationHistory())],
            recordedStrength: ObservationRecordings(stored: [recording]),
            calendar: calendar,
            format: Format(locale: Locale(identifier: "en_US"))
        )
        await model.load(now: now)
        #expect(lines(model, "lifting") == [
            "Not shown: comparing needs your sets with their equipment, technique and training phase, "
                + "which are not recorded yet."
        ])
        #expect(lines(model, "recovery") == [
            "Not shown: confirmed rest days and sleep opportunity are not recorded yet."
        ])
    }

    @Test func cardioAloneIsTrainingForRecovery() async {
        var history = ObservationHistory()
        history.cardio = [
            CardioActivity(id: "ride", source: .garmin, kind: .cycling, startedAt: date(6, 1), durationSeconds: 3_600)
        ]
        let model = model(ObservationStore(history))
        await model.load(now: now)
        #expect(lines(model, "lifting") == ["Not shown: there is no recorded lifting in these dates."])
        #expect(lines(model, "recovery") == [
            "Not shown: confirmed rest days and sleep opportunity are not recorded yet."
        ])
    }

    @Test func otherExclusionsAreNamed() async {
        var history = ObservationHistory.running(calendar: calendar, clusters: 5)
        history.metrics[2].sleepSeconds = 6.5 * 3_600
        history.runs[4].elapsedSeconds = 2_400
        history.metrics[6].sleepEnd = nil
        let model = model(ObservationStore(history))
        await model.load(now: now)
        let shown = lines(model, "running")
        #expect(shown.contains("Runs after 6 to 7 hours of sleep, between the two groups: 1."))
        #expect(shown.contains("Runs with pauses, walking or standing: 1."))
        #expect(shown.contains("Runs without a recorded night before them: 1."))
        #expect(shown.contains("First recordings of a route, used only to make it familiar: 2."))
        #expect(shown.contains { $0.hasPrefix("Runs without a comparable partner within 14 days: ") })
    }

    @Test(arguments: [true, false])
    func aFailedReadOfOtherTrainingIsNotTreatedAsNone(cardio: Bool) async {
        let store = ObservationStore(.running(calendar: calendar))
        if cardio { await store.fail(cardio: true) }
        let model = RecoveryProgressModel(
            sources: [store], checkIns: store, profiles: store,
            recordedStrength: cardio ? nil : UnreadableObservationRecordings(), calendar: calendar
        )
        await model.load(now: now)
        #expect(lines(model, "running") == ["Not shown: some records could not be read, so nothing was compared."])
    }
}
