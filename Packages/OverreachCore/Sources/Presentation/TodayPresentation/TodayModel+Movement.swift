import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

extension TodayModel {
    /// Steps and walks against the usual day (ADR-0010): spikes, very low days and recovery walks.
    public var movementNotes: [MovementNote] {
        guard showsTrainingGuidance else { return [] }
        guard let now = movementNow,
              let day = calendar.dateInterval(of: .day, for: now) else { return movementAdvice }
        let summary = MovementNote.dogWalkSummary(
            walks: movementWalks, answers: companionAnswers.values, routine: movementRoutine,
            during: day, format: format
        )
        return movementAdvice + (summary.map { [$0] } ?? [])
    }

    /// "With Nanoq?" for the latest recent walk nobody has answered yet.
    public var dogWalkQuestion: DogWalkQuestion? {
        guard let now = movementNow else { return nil }
        return DogWalkQuestion.next(
            walks: movementWalks, answers: companionAnswers.values, routine: movementRoutine, now: now,
            in: .init(calendar: calendar, format: format)
        )
    }

    /// "With Nanoq?" for the newest completed, unanswered run in the last two days.
    public var dogRunQuestion: DogRunQuestion? {
        guard let now = movementNow, let routine = questionProfile?.walkingRoutine else { return nil }
        return DogRunQuestion.next(runs: dogRunCandidates, answers: dogRunAnswers, routine: routine, now: now,
                                   in: .init(calendar: calendar, format: format))
    }

    /// Use activity-source steps for older walking baselines and prefer merged metric steps where available.
    func updateMovement(
        _ snapshot: TrainingRecordLoader.Snapshot, today: CalendarDay, now: Date, profile: AthleteProfile?,
        schedule: MovementNote.Schedule
    ) {
        let activity = snapshot.record.activity
        movementWalks = snapshot.walkOriginals
        movementRoutine = profile?.walkingRoutine ?? WalkingRoutine()
        movementNow = now
        let baseline = EverydayMovement.baseline(activity, before: today, calendar: calendar)
        usualSteps = baseline.steps
        let signals = EverydayMovement.signals(activity, today: today, calendar: calendar)
        let canSuggestActivity = symptomAdvice == nil
        movementAdvice = MovementNote.notes(
            signals: signals, suggestsRecoveryWalk: canSuggestActivity && (readiness.level == .red || schedule.isRest),
            routine: movementRoutine, today: today, format: format,
            suggestActivity: canSuggestActivity, hasLegSession: schedule.hasLegSession && canSuggestActivity
        )
        if canSuggestActivity, !snapshot.sessionsFailed,
           let note = MovementNote.legSession(
               LowerBodyLoad.lastHeavy(
                   sessions: snapshot.record.sessions, exercises: snapshot.record.exercises, now: now,
                   calendar: calendar
               ),
               soreness: checkIn?.soreness,
               previousSoreness: snapshot.record.checkIns
                   .first { $0.day == today.adding(days: -1, calendar: calendar) }?.soreness,
               format: format
           ) {
            movementAdvice.append(note)
        }
    }

    /// One tap on Yes or No. The answer is kept for this walk and teaches the usual dog walk times.
    public func answerDogWalk(withDog: Bool) {
        guard let question = dogWalkQuestion else { return }
        companionAnswers.answer(question.walk, among: movementWalks, withDog: withDog)
        if pendingPrompt == .dogWalk { dismissPendingPrompt() }
    }

    public func answerDogRun(_ question: DogRunQuestion, withDog: Bool) {
        guard let current = dogRunQuestion, current.key == question.key else { return }
        let wasPending = pendingPrompt == .dogRun
        dogRunAnswers.record(withDog, for: current.key, linked: current.run.match)
        if wasPending { dismissPendingPrompt() }
    }
}
