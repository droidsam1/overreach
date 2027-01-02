import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

extension TodayModel {
    public var weekReplanReason: String? { weekReplanPreview?.leadingReason }

    func makeWeekPreview(_ review: WeekReplanReview?, routines: [Routine]) -> WeekReplanPreview? {
        review.map {
            WeekReplanPreview(proposal: $0.proposal, original: $0.originalGoal, routines: routines, calendar: calendar)
        }
    }

    func assess(
        _ snapshot: TrainingRecordLoader.Snapshot, profile: AthleteProfile?, now: Date
    ) async -> (DailyAssessment?, WeekReplanReview?) {
        let settings = readinessSettings
        let calendar = calendar
        return await Task.detached(priority: .userInitiated) {
            let assessment = try? CheckedDailyAssessment.assess(
                snapshot, profile: profile, now: now, settings: settings, calendar: calendar
            )
            guard assessment != nil else { return (nil, nil) }
            let weekReplan = snapshot.weekReplan(
                profile: profile, now: now, readinessSettings: settings, calendar: calendar
            )
            return (assessment, weekReplan)
        }.value
    }

    func showCalculationFailure(_ trace: DiagnosticTrace, today: CalendarDay, cycle: CycleToday) async {
        await trace.record(.trainingAssessment, .failed(reason: .calculation))
        guard activeLoad == trace.id, !Task.isCancelled else { return }
        diagnosticAttemptID = trace.id
        resetForLoad()
        // A referral does not depend on the calculation that failed.
        cycleToday = cycle
        readiness = Readiness(level: .unknown, reasons: [.missingData])
        metrics = nil
        week = []
        recentNights = []
        loadedDay = today
        trainingReadFailed = true
        assessmentFailed = true
    }

    func reconcileProfile(
        _ storedProfile: AthleteProfile?, snapshot: TrainingRecordLoader.Snapshot,
        choices: ActivityMatchChoices, now: Date
    ) async -> (AthleteProfile?, [RunLinkSuggestion]) {
        var profile = storedProfile
        var linkSuggestions: [RunLinkSuggestion] = []
        if let storedProfile, let profiles {
            let runs = RunDeduplication.resolve(snapshot.runOriginals, choices: choices.runs)
                .activities(for: .planCompletion)
            profile = await RunCompletionSync.reconcile(
                storedProfile, runs: runs, sessions: snapshot.sessionsFailed ? [] : snapshot.record.sessions,
                repository: profiles, now: now, calendar: calendar
            )
            if let goal = profile?.goal, goal.kind == .hybrid {
                let candidates = runs.map { $0.applying(profile?.timeTrialRuns ?? []) }
                linkSuggestions = NearbyRunMatching.find(
                    schedule: goal.scheduledRuns, runs: candidates, now: now, calendar: calendar
                ).suggested.map { RunLinkSuggestion($0, calendar: calendar) }
            }
        }
        return (profile, linkSuggestions)
    }

    func recordAssessment(_ assessment: DailyAssessment, trace: DiagnosticTrace) async {
        let outcome: DiagnosticOutcome = if assessment.checkInAvailability == .unavailable {
            .failed(reason: .persistence)
        } else if assessment.availableReadiness.level == .unknown {
            .failed(reason: .missingInputs)
        } else {
            .succeeded
        }
        await trace.record(.trainingAssessment, outcome)
    }
    /// Asks every source for access (the Apple Health permission sheet), then reloads.
    public func connectHealth(now: Date = .now) async {
        accessError = nil
        for source in sources {
            do {
                try await source.requestAccess()
            } catch {
                accessError = L10n.format(
                    "{1} could not ask for permission: {2}", source.kind.displayName, error.localizedDescription
                )
            }
        }
        await load(now: now)
    }
    func date(_ day: CalendarDay) -> String {
        let formatter = DateFormatter()
        formatter.locale = format.locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: day.startDate(in: calendar))
    }
}
