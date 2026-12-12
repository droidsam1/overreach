import Analytics
import Domain
import Foundation

public enum RunCompletionSync {
    private enum SyncError: Error { case unchanged }

    /// Merge links into the latest schedule so a refresh cannot overwrite user edits.
    public static func reconcile(
        _ profile: AthleteProfile, runs: [RunActivity], repository: any ProfileRepository,
        now: Date, calendar: Calendar
    ) async -> AthleteProfile {
        guard let goal = profile.goal, goal.kind == .hybrid else { return profile }
        let candidates = runs.map { $0.applying(profile.timeTrialRuns ?? []) }
        let links = NearbyRunMatching.find(schedule: goal.scheduledRuns, runs: candidates, now: now, calendar: calendar)
        guard !links.automatic.isEmpty else { return profile }
        do {
            try await repository.updateProfile { latest in
                guard var current = latest.goal, current.kind == .hybrid else { throw SyncError.unchanged }
                let schedule = current.scheduledRuns
                let candidates = runs.map { $0.applying(latest.timeTrialRuns ?? []) }
                let matches = NearbyRunMatching.find(
                    schedule: schedule, runs: candidates, now: now, calendar: calendar
                )
                guard !matches.automatic.isEmpty else { throw SyncError.unchanged }
                current.setRunningSchedule(schedule.map { entry in
                    matches.automatic[entry.id].map { entry.updatingCompletion($0) } ?? entry
                })
                latest.goal = current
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
                schedule[index] = schedule[index].updatingCompletion(match.completion)
                goal.setRunningSchedule(schedule)
                profile.goal = goal
            }
            return true
        } catch {
            return false
        }
    }
}
