import Analytics
import Domain
import Foundation

public enum RunCompletionSync {
    private enum SyncError: Error { case unchanged }

    private static func reconciled(
        _ profile: AthleteProfile, runs: [RunActivity], sessions: [StrengthSession], now: Date, calendar: Calendar
    ) -> TrainingGoal? {
        guard var goal = profile.goal, goal.kind == .hybrid else { return nil }
        let strength = EarlyCompletion.strength(
            goal.scheduledStrength, sessions: sessions, now: now, calendar: calendar
        )
        if strength != goal.scheduledStrength { goal.setStrengthSchedule(strength) }
        if !runs.isEmpty {
            let candidates = runs.map { $0.applying(profile.timeTrialRuns ?? []) }
            let links = NearbyRunMatching.find(
                schedule: goal.scheduledRuns, runs: candidates, now: now, calendar: calendar
            )
            if !links.automatic.isEmpty {
                goal.setRunningSchedule(goal.scheduledRuns.map { entry in
                    guard let completion = links.automatic[entry.id] else { return entry }
                    // Preserve the existing late-sync link on its scheduled day for yesterday's recording.
                    guard calendar.isDate(completion.startedAt, inSameDayAs: now) else {
                        return entry.updatingCompletion(completion)
                    }
                    return EarlyCompletion.run(entry, completion: completion, calendar: calendar)
                })
            }
        }
        return goal == profile.goal ? nil : goal
    }

    /// Check again against the latest schedule so a refresh cannot overwrite user edits.
    public static func reconcile(
        _ profile: AthleteProfile, runs: [RunActivity], sessions: [StrengthSession] = [],
        repository: any ProfileRepository, now: Date, calendar: Calendar
    ) async -> AthleteProfile {
        guard reconciled(profile, runs: runs, sessions: sessions, now: now, calendar: calendar) != nil else {
            return profile
        }
        do {
            try await repository.updateProfile { latest in
                guard let goal = reconciled(latest, runs: runs, sessions: sessions, now: now, calendar: calendar)
                else { throw SyncError.unchanged }
                latest.goal = goal
            }
        } catch is SyncError {
            // Another refresh or a user edit already resolved the candidates.
        } catch {
            return profile
        }
        return (try? await repository.profile()) ?? profile
    }

    public static func confirm(
        _ match: NearbyRunMatching.Candidate, repository: any ProfileRepository, calendar: Calendar
    ) async -> Bool {
        do {
            try await repository.updateProfile { profile in
                guard var goal = profile.goal, goal.kind == .hybrid else { throw SyncError.unchanged }
                var schedule = goal.scheduledRuns
                guard match.activity.applying(profile.timeTrialRuns ?? []).isTimeTrial != true,
                      let index = schedule.firstIndex(of: match.entry),
                      NearbyRunMatching.isCompatible(match.activity, with: schedule[index], calendar: calendar),
                      !schedule.compactMap(\.completion).contains(where: { $0.matches(match.activity) }) else {
                    throw SyncError.unchanged
                }
                let linked = EarlyCompletion.run(schedule[index], completion: match.completion, calendar: calendar)
                guard !schedule.contains(where: { $0.day == linked.day && $0.purpose == .rest }) else {
                    throw SyncError.unchanged
                }
                schedule[index] = linked
                goal.setRunningSchedule(schedule)
                profile.goal = goal
            }
            return true
        } catch {
            return false
        }
    }
}
