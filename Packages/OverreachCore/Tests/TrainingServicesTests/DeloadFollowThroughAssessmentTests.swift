import Domain
import Foundation
import Testing
import TrainingServices

@Suite("Shared accepted-week follow-through")
struct DeloadFollowThroughAssessmentTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let start = CalendarDay(year: 2026, month: 12, day: 1)
    private let exercise = Exercise(name: "Squat", primaryMuscles: [.quadriceps], equipment: .barbell)
    private var now: Date { start.adding(days: 8, calendar: calendar).startDate(in: calendar) }
    private var profile: AthleteProfile {
        AthleteProfile(deloads: [.init(start: start, days: 7, followUp: .init(acceptedOn: start))])
    }

    private func session(offset: Int, sets: Int = 2) -> StrengthSession {
        let date = start.adding(days: offset, calendar: calendar).startDate(in: calendar)
        return StrengthSession(
            name: "Legs", startedAt: date, endedAt: date.addingTimeInterval(3_600),
            entries: [.init(exerciseID: exercise.id, sets: (0..<sets).map { _ in WorkoutSet(reps: 5) })]
        )
    }

    @Test func mirrorsAndHighRunningWeekStaySeparateFromSets() throws {
        let logged = session(offset: 1)
        let recordings: [RecordedStrengthActivity] = [.init(
            id: "watch", source: .garmin, startedAt: logged.startedAt, durationSeconds: 3_600, totalSets: 99
        ), .init(id: "mirror", source: .appleHealth, startedAt: logged.startedAt, durationSeconds: 3_600)]
        let runs = (1...6).map { offset in
            RunActivity(
                id: String(offset), source: .garmin,
                startedAt: start.adding(days: offset, calendar: calendar).startDate(in: calendar),
                durationSeconds: 7_200, distanceMeters: 20_000
            )
        }
        let training = TrainingRecord(
            sessions: [session(offset: -6, sets: 4), logged, logged], exercises: [exercise], settings: [:],
            runs: runs, recordings: recordings
        )
        let result = try #require(DeloadFollowThroughAssessment.assess(
            profile: profile, training: training, familiarStrengthDue: true, now: now, calendar: calendar
        ))
        #expect(result.logged.sessions == 1 && result.logged.workingSets == 2)
        #expect(result.logged.setsWithEffort == 0 && result.logged.averageRPE == nil)
        #expect(result.reference?.workingSets == 4)
        #expect(result.unloggedStrengthSessions == 0)
        #expect(result.runs == 6)
    }

    @Test func missingMappingSourceChangesAndSparseHistorySuppressComparison() throws {
        var training = TrainingRecord(
            sessions: [session(offset: 1), session(offset: -6)], exercises: [], settings: [:]
        )
        func assess() throws -> DeloadFollowThroughAssessment {
            try #require(DeloadFollowThroughAssessment.assess(
                profile: profile, training: training, familiarStrengthDue: true, now: now, calendar: calendar
            ))
        }
        #expect(try assess().reference == nil)
        training.exercises = [exercise]
        training.sessions[1].source = .strongImport
        #expect(try assess().reference == nil)
        training.sessions.removeLast()
        training.runReadFailed = true
        #expect(try assess().reference == nil)
        #expect(try assess().runs == nil)
        training.recordings = [.init(
            id: "unlogged", source: .garmin,
            startedAt: start.adding(days: 3, calendar: calendar).startDate(in: calendar),
            durationSeconds: 3_600, totalSets: 12
        )]
        #expect(try assess().unloggedStrengthSessions == 1)
        #expect(try assess().logged.workingSets == 2)
    }

    @Test func ongoingOldAndAnsweredRecordsDoNotPromptNorDoesAnUnfamiliarSession() {
        let training = TrainingRecord(sessions: [], exercises: [], settings: [:])
        #expect(DeloadFollowThroughAssessment.assess(
            profile: profile, training: training, familiarStrengthDue: false, now: now, calendar: calendar
        ) == nil)
        var ongoing = profile
        ongoing.deloads.append(.init(start: start.adding(days: 7, calendar: calendar), days: 7))
        #expect(DeloadFollowThroughAssessment.assess(
            profile: ongoing, training: training, familiarStrengthDue: true, now: now, calendar: calendar
        ) == nil)
        var answered = profile
        answered.deloads[0].followUp?.record(.aboutTheSame, on: start)
        #expect(DeloadFollowThroughAssessment.assess(
            profile: answered, training: training, familiarStrengthDue: true, now: now, calendar: calendar
        ) == nil)
    }
}
