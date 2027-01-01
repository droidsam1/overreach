import Domain
import Foundation
import Testing

@testable import RecommendationReplay

extension RecommendationReplayTests {
    private var policy: PolicyRevision { PolicyRevision(family: "private policy", revision: 2) }

    private func strengthSession(_ start: Date, exercise: UUID, reps: Int, rpe: Double) -> StrengthSession {
        let set = WorkoutSet(weightKg: 50, reps: reps, rpe: rpe, completedAt: start.addingTimeInterval(60))
        var target = RecordedExerciseTarget(sets: [.init(weightKg: 50, reps: 5, targetRPE: 8)],
                                            unavailableSetIndices: [])
        target.performedSetIDs = [0: set.id]
        let entry = ExerciseEntry(exerciseID: exercise, sets: [set], recordedStrengthTarget: target)
        return StrengthSession(name: "Private", startedAt: start, endedAt: start.addingTimeInterval(3600),
                               entries: [entry])
    }

    @Test func rejectsAmbiguousExercisesAndPartners() {
        let start = Date(timeIntervalSince1970: 1_767_312_000)
        let firstExercise = UUID()
        let secondExercise = UUID()
        var baseline = strengthSession(start, exercise: firstExercise, reps: 5, rpe: 8)
        var next = strengthSession(start.addingTimeInterval(86_400), exercise: firstExercise, reps: 6, rpe: 7)
        baseline.entries += strengthSession(start, exercise: secondExercise, reps: 5, rpe: 8).entries
        next.entries += strengthSession(start, exercise: secondExercise, reps: 6, rpe: 7).entries
        baseline.entries[0].sets[0].rpe = nil
        baseline.entries[1].sets[0].reps = nil
        let context = ProspectiveInput.Context(comparisonID: UUID(), baselineSessionID: baseline.id.uuidString,
            nextSessionID: next.id.uuidString, confirmed: true)
        let sources = ProspectiveCounts.Sources(BackupDocument(createdAt: start, sessions: [baseline, next]))
        #expect(sources.performanceChange(context, measure: .strength, recordID: nil) == nil)
        #expect(sources.performanceChange(context, measure: .strengthRPE, recordID: nil) == nil)
        #expect(sources.uniquePartner(baseline.id.uuidString, sport: .strength, before: next.startedAt) != nil)
        #expect(sources.uniquePartner(baseline.id.uuidString, sport: .strength, before: start) == nil)
        #expect(sources.uniquePartner(baseline.id.uuidString, sport: .strength,
                                      before: start.addingTimeInterval(4 * 86_400)) == nil)
        #expect(sources.hasActivity(.strength, from: start.addingTimeInterval(1800),
                                    through: start.addingTimeInterval(7200)))
        var extra = baseline
        extra.entries.removeLast()
        extra.entries[0].sets.insert(WorkoutSet(weightKg: 50, reps: 4), at: 0)
        let unlinked = ProspectiveCounts.Sources(BackupDocument(createdAt: start, sessions: [extra, next]))
        #expect(unlinked.performanceChange(context, measure: .strength, recordID: nil) == nil)
    }

    @Test func ordersNextSetFollowUpWithinTheSameDay() throws {
        let day = Date(timeIntervalSince1970: 1_767_312_000)
        let exercise = UUID()
        var baseline = strengthSession(day.addingTimeInterval(7 * 3600), exercise: exercise, reps: 5, rpe: 8)
        var next = strengthSession(day.addingTimeInterval(19 * 3600), exercise: exercise, reps: 6, rpe: 7)
        let entry = baseline.entries[0]
        let record = RecommendationRecord(shownAt: day.addingTimeInterval(8 * 3600), policy: policy,
            entryID: entry.id, sourceSetID: entry.sets[0].id,
            base: .init(weightKg: 50, reps: 5, targetRPE: 8),
            proposed: .init(weightKg: 50, reps: 6, targetRPE: 8),
            sets: [.init(setID: entry.sets[0].id, mode: "manual", wasApplied: true,
                         action: RecommendationRecord.SetOutcome.applied)])
        baseline.recommendationLog = .init(automaticAtStart: false, records: [record])
        let id = UUID()
        var context = ProspectiveInput.Context(comparisonID: UUID(), baselineSessionID: baseline.id.uuidString,
            nextSessionID: next.id.uuidString, confirmed: true, decisionID: id,
            evidenceSessionID: next.id.uuidString, evidenceTime: next.startedAt)
        var input = ProspectiveInput(consent: true, start: "2026-01-01", stoppedOn: nil,
            decisions: [.init(id: id, policy: policy, sport: .strength, exposure: .nextSet,
                              day: "2026-01-02", response: .accepted, recommendationID: record.id)],
            followUps: [.init(decisionID: id, policy: policy, measure: .strength, day: "2026-01-02",
                              sessionID: next.id.uuidString, comparable: true, context: context)])
        let backup = BackupDocument(createdAt: day, sessions: [baseline, next])
        #expect(try ProspectiveCounts(input: input, backup: backup).unmatchedFollowUps == 0)
        next.startedAt = day.addingTimeInterval(7.5 * 3600)
        context.evidenceTime = next.startedAt
        input.followUps[0].context = context
        let reversed = BackupDocument(createdAt: day, sessions: [baseline, next])
        #expect(try ProspectiveCounts(input: input, backup: reversed).unmatchedFollowUps == 1)
    }

    @Test func separatesWindowsSportsResponsesAndMissingFollowUp() throws {
        let exercise = UUID()
        let session = strengthSession(Date(timeIntervalSince1970: 1_767_484_800), exercise: exercise, reps: 6, rpe: 7)
        let baseline = strengthSession(Date(timeIntervalSince1970: 1_767_225_600), exercise: exercise, reps: 5, rpe: 8)
        let first = UUID()
        let blockID = UUID()
        let input = ProspectiveInput(
            consent: true, start: "2026-01-01", stoppedOn: nil,
            decisions: [
                .init(id: first, policy: policy, sport: .strength, exposure: .session,
                      day: "2026-01-02", response: .accepted, recommendationID: nil, evidenceID: blockID),
                .init(id: UUID(), policy: policy, sport: .running, exposure: .session,
                      day: "2026-01-14", response: .declined, recommendationID: nil),
                .init(id: UUID(), policy: policy, sport: .strength, exposure: .deload,
                      day: "2026-01-15", response: .overridden, recommendationID: nil),
                .init(id: UUID(), policy: nil, sport: .running, exposure: .pairing,
                      day: "2026-01-28", response: .unobserved, recommendationID: nil),
                .init(id: UUID(), policy: policy, sport: .running, exposure: .session,
                      day: "2026-01-29", response: .accepted, recommendationID: nil),
            ],
            followUps: [
                .init(decisionID: first, policy: policy, measure: .strength, day: "2026-01-04",
                      sessionID: session.id.uuidString, comparable: true,
                      context: .init(comparisonID: UUID(), baselineSessionID: baseline.id.uuidString,
                                     nextSessionID: session.id.uuidString, confirmed: true, blockID: blockID,
                                     decisionID: first, evidenceSessionID: session.id.uuidString,
                                     evidenceTime: session.startedAt),
                      change: .higher),
                .init(decisionID: first, policy: .init(family: "private policy", revision: 1),
                      measure: .strength, day: "2026-01-04", sessionID: session.id.uuidString, comparable: true),
            ]
        )
        let backup = BackupDocument(createdAt: Date(), sessions: [baseline, session])
        let counts = try ProspectiveCounts(input: input, backup: backup)
        #expect(counts.excluded == 1)
        #expect(counts.unmatchedFollowUps == 1)
        #expect(counts.groups.count == 4)
        let block = ProspectiveCounts.Group(policy: policy, sport: .strength, exposure: .session, window: 1)
        let deload = ProspectiveCounts.Group(policy: policy, sport: .strength, exposure: .deload, window: 2)
        #expect(counts.groups[block]?.changes[.strength]?[.higher] == 1)
        #expect(counts.groups[block]?.matched[.strength] == 1)
        #expect(counts.groups[.init(policy: policy, sport: .running, exposure: .session, window: 1)]?.unavailable == 1)
        #expect(counts.groups[deload]?.responses[.overridden] == 1)
        #expect(counts.groups[.init(policy: nil, sport: .running, exposure: .pairing, window: 2)]?.unknownPolicy == 1)
        for secret in [session.id.uuidString, first.uuidString, "Private name", "private policy", "2026-01"] {
            #expect(!counts.report.contains(secret))
        }
        #expect(counts.report.contains("Recorded changes"))
    }

    @Test func reportsSeparateStrengthMeasuresForOneComparison() throws {
        let exercise = UUID()
        let baseline = strengthSession(Date(timeIntervalSince1970: 1_767_225_600), exercise: exercise, reps: 5, rpe: 8)
        let next = strengthSession(Date(timeIntervalSince1970: 1_767_484_800), exercise: exercise, reps: 6, rpe: 7)
        let id = UUID()
        let context = ProspectiveInput.Context(comparisonID: UUID(), baselineSessionID: baseline.id.uuidString,
            nextSessionID: next.id.uuidString, confirmed: true, decisionID: id,
            evidenceSessionID: next.id.uuidString, evidenceTime: next.startedAt)
        let input = ProspectiveInput(consent: true, start: "2026-01-01", stoppedOn: nil,
            decisions: [.init(id: id, policy: policy, sport: .strength, exposure: .session,
                              day: "2026-01-02", response: .accepted, recommendationID: nil)],
            followUps: [.init(decisionID: id, policy: policy, measure: .strength, day: "2026-01-04",
                              sessionID: next.id.uuidString, comparable: true, context: context, change: .higher),
                        .init(decisionID: id, policy: policy, measure: .strengthRPE, day: "2026-01-04",
                              sessionID: next.id.uuidString, comparable: true, context: context, change: .lower)])
        let backup = BackupDocument(createdAt: Date(), sessions: [baseline, next])
        let counts = try ProspectiveCounts(input: input, backup: backup)
        let tally = counts.groups.values.first
        #expect(tally?.changes[.strength]?[.higher] == 1)
        #expect(tally?.changes[.strengthRPE]?[.lower] == 1)
        var partial = input
        partial.followUps.removeLast()
        let incomplete = try ProspectiveCounts(input: partial, backup: backup)
        #expect(incomplete.groups.values.first?.missingMeasures[.strengthRPE] == 1)
        #expect(incomplete.report.contains("Missing prespecified measures"))
        partial = input
        partial.decisions[0].measures = [.strength]
        let restricted = try ProspectiveCounts(input: partial, backup: backup)
        #expect(restricted.unmatchedFollowUps == 1)
        #expect(restricted.groups.values.first?.matched[.strengthRPE] == nil)
        var empty = backup
        empty.sessions[0].entries = []
        let unrecorded = try ProspectiveCounts(input: input, backup: empty)
        #expect(unrecorded.unmatchedFollowUps == 2)
        let protocolData = try JSONEncoder().encode(input)
        let backupData = try BackupCodec.encode(backup)
        let report = try ReplayCommand.report(arguments: ["backup", "--prospective", "protocol"]) {
            $0 == "backup" ? backupData : protocolData
        }
        #expect(report.contains("Recorded changes"))
    }

    @Test func emptyLegacyStoppedAndInvalidInputs() throws {
        let backup = BackupDocument(createdAt: Date())
        var input = ProspectiveInput(consent: true, start: "2026-01-01", stoppedOn: "2026-01-15",
                                     decisions: [], followUps: [])
        let counts = try ProspectiveCounts(input: input, backup: backup)
        #expect(counts.stopped)
        #expect(counts.stopWindow == 2)
        #expect(counts.report.contains("No eligible decisions"))
        input.consent = false
        #expect(throws: ProspectiveCounts.Invalid.self) { try ProspectiveCounts(input: input, backup: backup) }
        input.consent = true
        input.start = "2026-02-30"
        #expect(throws: ProspectiveCounts.Invalid.self) { try ProspectiveCounts(input: input, backup: backup) }
    }

    @Test func rejectsUnmatchedNextSetAndLegacyRecords() throws {
        var legacy = BackupDocument(createdAt: Date(), sessions: [
            StrengthSession(name: "Private", startedAt: Date())
        ])
        legacy.formatVersion = 1
        let restored = try BackupCodec.decode(BackupCodec.encode(legacy))
        let input = ProspectiveInput(consent: true, start: "2026-01-01", stoppedOn: nil,
                                    decisions: [.init(id: UUID(), policy: policy, sport: .strength,
                                                      exposure: .nextSet, day: "2026-01-02",
                                                      response: .accepted, recommendationID: UUID())],
                                    followUps: [])
        let counts = try ProspectiveCounts(input: input, backup: restored)
        #expect(counts.excluded == 1)
        #expect(counts.groups.isEmpty)
    }

    @Test func rejectsUnconfirmedAndInterveningComparisons() throws {
        func session(_ day: Double) -> StrengthSession {
            StrengthSession(name: "Private", startedAt: Date(timeIntervalSince1970: day),
                            endedAt: Date(timeIntervalSince1970: day + 3600))
        }
        let baseline = session(1_767_225_600)
        let intervening = session(1_767_398_400)
        let next = session(1_767_484_800)
        let id = UUID()
        let input = ProspectiveInput(consent: true, start: "2026-01-01", stoppedOn: nil,
            decisions: [.init(id: id, policy: policy, sport: .strength, exposure: .deload,
                              day: "2026-01-02", response: .accepted, recommendationID: nil)],
            followUps: [.init(decisionID: id, policy: policy, measure: .strength, day: "2026-01-04",
                               sessionID: next.id.uuidString, comparable: true,
                               context: .init(comparisonID: UUID(), baselineSessionID: baseline.id.uuidString,
                                              nextSessionID: next.id.uuidString, confirmed: true))])
        let counts = try ProspectiveCounts(input: input, backup: BackupDocument(
            createdAt: Date(), sessions: [baseline, intervening, next]))
        #expect(counts.unmatchedFollowUps == 1)
        #expect(counts.groups.values.first?.unavailable == 1)
    }

    @Test func preservesOriginalWindowForReschedules() throws {
        let plan: [ProspectiveInput.PlanSession] = [
            .init(id: UUID(), originalDay: "2026-01-14", revisedDay: "2026-01-16",
                  completedDay: "2026-01-16", change: "rescheduled"),
            .init(id: UUID(), originalDay: "2026-01-15", revisedDay: nil,
                  completedDay: nil, change: "cancelled"),
            .init(id: UUID(), originalDay: "2026-01-16", revisedDay: nil,
                  completedDay: "2026-01-16", change: "added"),
        ]
        let input = ProspectiveInput(consent: true, start: "2026-01-01", stoppedOn: nil,
                                     plan: plan, decisions: [], followUps: [])
        let counts = try ProspectiveCounts(input: input, backup: BackupDocument(createdAt: Date()))
        #expect(counts.planCompleted[1] == 1)
        #expect(counts.planOriginal[2] == 1)
        #expect(counts.planRevised[2] == 2)
        #expect(counts.planRevisedCompleted[2] == 2)
    }

    @Test func separatesNextSetModesAndDirections() throws {
        let day = Date(timeIntervalSince1970: 1_767_312_000)
        let base = RecordedExerciseTarget.Set(weightKg: 50, reps: 8, targetRPE: 8)
        func record(_ weight: Double?, mode: String) -> RecommendationRecord {
            let proposed = weight.map { RecordedExerciseTarget.Set(weightKg: $0, reps: 8, targetRPE: 8) }
            return RecommendationRecord(shownAt: day, policy: policy, entryID: UUID(), sourceSetID: UUID(),
                                        base: base, proposed: proposed,
                                        sets: [.init(setID: UUID(), mode: mode, wasApplied: true,
                                                     action: RecommendationRecord.SetOutcome.applied)])
        }
        let records = [record(55, mode: "manual"), record(45, mode: "automatic"), record(nil, mode: "manual")]
        var session = StrengthSession(name: "Private", startedAt: day)
        session.recommendationLog = .init(automaticAtStart: false, records: records)
        let decisions = records.map {
            ProspectiveInput.Decision(id: UUID(), policy: policy, sport: .strength, exposure: .nextSet,
                                      day: "2026-01-02", response: .accepted, recommendationID: $0.id)
        }
        let input = ProspectiveInput(consent: true, start: "2026-01-01", stoppedOn: nil,
                                     decisions: decisions, followUps: [])
        let counts = try ProspectiveCounts(input: input, backup: BackupDocument(createdAt: day, sessions: [session]))
        #expect(counts.excluded == 1)
        #expect(counts.groups.count == 2)
    }

    @Test func countsOnlyUniqueInWindowWithdrawals() throws {
        let day = Date(timeIntervalSince1970: 1_767_312_000)
        let base = RecordedExerciseTarget.Set(weightKg: 50, reps: 8, targetRPE: 8)
        let record = RecommendationRecord(shownAt: day, policy: policy, entryID: UUID(), sourceSetID: UUID(),
            base: base, proposed: nil, sets: [.init(setID: UUID(), mode: "manual", wasApplied: false,
                                                   action: RecommendationRecord.SetOutcome.withdrawn)])
        var session = StrengthSession(name: "Private", startedAt: day)
        session.recommendationLog = .init(automaticAtStart: false, records: [record])
        let decision = ProspectiveInput.Decision(id: UUID(), policy: policy, sport: .strength, exposure: .nextSet,
            day: "2026-01-02", response: .unknown, recommendationID: record.id)
        var duplicate = decision
        duplicate.id = UUID()
        var outside = decision
        outside.id = UUID()
        outside.day = "2025-12-31"
        var wrongPolicy = decision
        wrongPolicy.id = UUID()
        wrongPolicy.policy = nil
        let input = ProspectiveInput(consent: true, start: "2026-01-01", stoppedOn: nil,
            decisions: [decision, duplicate, outside, wrongPolicy], followUps: [])
        let backup = BackupDocument(createdAt: day, sessions: [session])
        for decisions in [input.decisions, Array(input.decisions.reversed())] {
            var reordered = input
            reordered.decisions = decisions
            let counts = try ProspectiveCounts(input: reordered, backup: backup)
            #expect(counts.withdrawn == 0)
            #expect(counts.excluded == 4)
        }
        var unique = input
        unique.decisions = [decision, outside]
        let counts = try ProspectiveCounts(input: unique, backup: backup)
        #expect(counts.withdrawn == 1)
        #expect(counts.excluded == 1)
    }

    @Test func rejectsSameDayInterveningAndTiedSessions() {
        let start = Date(timeIntervalSince1970: 1_767_225_600)
        func session(_ offset: Double) -> StrengthSession {
            StrengthSession(name: "Private", startedAt: start.addingTimeInterval(offset),
                            endedAt: start.addingTimeInterval(offset + 60))
        }
        let baseline = session(0)
        let middle = session(3600)
        let next = session(7200)
        let context = ProspectiveInput.Context(comparisonID: UUID(), baselineSessionID: baseline.id.uuidString,
                                               nextSessionID: next.id.uuidString, confirmed: true)
        let sources = ProspectiveCounts.Sources(BackupDocument(createdAt: start, sessions: [baseline, middle, next]))
        #expect(!sources.isNext(context, sport: .strength))
        let tied = ProspectiveCounts.Sources(BackupDocument(createdAt: start, sessions: [baseline, session(0), next]))
        #expect(!tied.isNext(context, sport: .strength))
    }

    @Test func absentAdverseReportsAreUnavailable() throws {
        let input = ProspectiveInput(consent: true, start: "2026-01-01", stoppedOn: nil,
                                     decisions: [], followUps: [])
        let counts = try ProspectiveCounts(input: input, backup: BackupDocument(createdAt: Date()))
        #expect(counts.report.contains("Adverse reports in weeks 1-2: unavailable"))
    }

    @Test func separatesRoutineDirectionsAndValidatesOrder() throws {
        let day = Date(timeIntervalSince1970: 1_767_312_000)
        let base = RecordedExerciseTarget.Set(weightKg: 50, reps: 8, targetRPE: 8)
        func record(_ weight: Double, mode: String) -> RecommendationRecord {
            RecommendationRecord(shownAt: day, policy: policy, entryID: UUID(), sourceSetID: UUID(),
                base: base, proposed: .init(weightKg: weight, reps: 8, targetRPE: 8),
                sets: [.init(setID: UUID(), mode: mode, wasApplied: true,
                             action: mode == "automatic" ? RecommendationRecord.SetOutcome.dismissed
                                 : RecommendationRecord.SetOutcome.applied)])
        }
        let records = [record(55, mode: "manual"), record(45, mode: "automatic")]
        var session = StrengthSession(name: "Private", startedAt: day)
        session.recommendationLog = .init(automaticAtStart: false, records: records)
        let routine = UUID()
        let decisions = records.enumerated().map { index, record in
            ProspectiveInput.Decision(id: UUID(), policy: policy, sport: .strength, exposure: .nextSet,
                day: "2026-01-02", response: index == 0 ? .accepted : .declined, recommendationID: record.id,
                routineID: routine, outcomeDefinition: "reps", order: 20_260_101 + index,
                automaticPreference: index == 0)
        }
        let backup = BackupDocument(createdAt: day, sessions: [session])
        var input = ProspectiveInput(consent: true, start: "2026-01-01", stoppedOn: nil,
                                     decisions: Array(decisions.reversed()), followUps: [])
        let counts = try ProspectiveCounts(input: input, backup: backup)
        #expect(counts.routineOffers.count == 2)
        #expect(counts.routineOffers.values.allSatisfy { $0.count == 1 })
        let increase = counts.routineOffers.first { $0.key.direction == "increase" }
        let reduction = counts.routineOffers.first { $0.key.direction == "reduction" }
        #expect(increase?.value[false] == 1)
        #expect(reduction?.value[true] == 1)
        #expect(increase.flatMap { counts.routineTallies[$0.key]?[false]?.missingMeasures[.strength] } == 1)
        #expect(reduction.flatMap { counts.routineTallies[$0.key]?[true]?.missingMeasures[.strengthRPE] } == 1)
        #expect(counts.report.contains("Routine outcomes"))
        #expect(counts.preferenceChanges == 1)
        let automatic = counts.groups.first { $0.key.mode == "automatic" }?.value
        #expect(automatic?.appliedOffers == 1)
        #expect(automatic?.responses[.declined] == 1)
        #expect(!counts.report.contains("20260101"))
        #expect(counts.report.contains("2 automatic"))
        input.decisions[0].order = input.decisions[1].order
        let ambiguous = try ProspectiveCounts(input: input, backup: backup)
        #expect(ambiguous.ambiguousOrders)
        #expect(ambiguous.routineOffers.isEmpty)
    }

    @Test func rejectsConflictingFollowUpsInEitherOrder() throws {
        let start = Date(timeIntervalSince1970: 1_767_225_600)
        let baseline = StrengthSession(name: "Private", startedAt: start, endedAt: start.addingTimeInterval(60))
        let next = StrengthSession(name: "Private", startedAt: start.addingTimeInterval(259_200),
                                   endedAt: start.addingTimeInterval(259_260))
        let id = UUID()
        let context = ProspectiveInput.Context(comparisonID: UUID(), baselineSessionID: baseline.id.uuidString,
            nextSessionID: next.id.uuidString, confirmed: true, decisionID: id,
            evidenceSessionID: next.id.uuidString, evidenceTime: next.startedAt)
        let follow = ProspectiveInput.FollowUp(decisionID: id, policy: policy, measure: .strength,
            day: "2026-01-04", sessionID: next.id.uuidString, comparable: true, context: context, change: .higher)
        var conflict = follow
        conflict.change = .lower
        let decision = ProspectiveInput.Decision(id: id, policy: policy, sport: .strength, exposure: .session,
            day: "2026-01-02", response: .accepted, recommendationID: nil)
        let backup = BackupDocument(createdAt: start, sessions: [baseline, next])
        for pair in [[follow, conflict], [conflict, follow]] {
            let input = ProspectiveInput(consent: true, start: "2026-01-01", stoppedOn: nil,
                                         decisions: [decision], followUps: pair)
            let counts = try ProspectiveCounts(input: input, backup: backup)
            #expect(counts.unmatchedFollowUps == 2)
            #expect(counts.groups.values.first?.unavailable == 1)
        }
    }

    @Test func validatesRecoveryNightsAndDeviceWithoutExportingSamples() throws {
        let start = Date(timeIntervalSince1970: 1_767_312_000)
        let session = StrengthSession(name: "Private", startedAt: start, endedAt: start.addingTimeInterval(3600))
        func night(_ day: Int, _ offset: Double, value: Double) -> DailyMetrics {
            var metric = DailyMetrics(day: CalendarDay(year: 2026, month: 1, day: day), sources: [.garmin])
            metric.hrvRMSSDMs = value
            metric.sleepSource = .garmin
            metric.sleepSeconds = 28_800
            metric.sleepStart = start.addingTimeInterval(offset)
            metric.sleepEnd = start.addingTimeInterval(offset + 28_800)
            return metric
        }
        let before = night(2, -43_200, value: 42)
        let after = night(3, 86_400, value: 45)
        let baseline = StrengthSession(name: "Private", startedAt: start.addingTimeInterval(-86_400),
                                       endedAt: start.addingTimeInterval(-82_800))
        let backup = BackupDocument(createdAt: start, sessions: [baseline, session],
                                   garmin: .init(metrics: [before, after]))
        var context = ProspectiveInput.Context(comparisonID: UUID(), baselineSessionID: "unused",
            nextSessionID: session.id.uuidString, confirmed: true, firstNightID: "2026-01-02",
            secondNightID: "2026-01-03", firstDeviceID: "watch", secondDeviceID: "watch")
        let sources = ProspectiveCounts.Sources(backup)
        #expect(sources.recoveryValid(context, sport: .strength))
        #expect(sources.recoveryChange(context) == .higher)
        let sparseBackup = BackupDocument(createdAt: start, sessions: [session],
            garmin: .init(metrics: [before, night(3, 4 * 86_400, value: 45)]))
        #expect(!ProspectiveCounts.Sources(sparseBackup).recoveryValid(context, sport: .strength))
        let id = UUID()
        context.baselineSessionID = baseline.id.uuidString
        context.decisionID = id
        context.evidenceSessionID = session.id.uuidString
        context.evidenceTime = session.startedAt
        var input = ProspectiveInput(consent: true, start: "2026-01-01", stoppedOn: nil,
            decisions: [.init(id: id, policy: policy, sport: .strength, exposure: .session,
                              day: "2026-01-01", response: .accepted, recommendationID: nil)],
            followUps: [.init(decisionID: id, policy: policy, measure: .recovery, day: "2026-01-02",
                              sessionID: session.id.uuidString, comparable: true, context: context)])
        input.decisions[0].measures = [.recovery]
        let early = try ProspectiveCounts(input: input, backup: backup)
        #expect(early.unmatchedFollowUps == 1)
        input.followUps[0].day = "2026-01-03"
        let observed = try ProspectiveCounts(input: input, backup: backup)
        #expect(observed.groups.values.first?.changes[.recovery]?[.higher] == 1)
        #expect(observed.report.contains("Strength RPE pairs | Running pairs | Recovery pairs"))
        context.secondDeviceID = "different"
        #expect(!sources.recoveryValid(context, sport: .strength))
        context.secondDeviceID = "watch"
        context.firstNightID = "missing"
        #expect(!sources.recoveryValid(context, sport: .strength))
    }

    @Test func rejectsSetFromAnotherWorkoutOrEntry() {
        let source = WorkoutSet(completedAt: Date())
        let alien = WorkoutSet(completedAt: Date())
        let entry = ExerciseEntry(exerciseID: UUID(), sets: [source])
        let record = RecommendationRecord(shownAt: Date(), policy: policy, entryID: entry.id,
            sourceSetID: source.id, base: .init(weightKg: 50, reps: 8, targetRPE: 8),
            proposed: .init(weightKg: 55, reps: 8, targetRPE: 8),
            sets: [.init(setID: alien.id, mode: "manual", wasApplied: true, action: "applied")])
        var owner = StrengthSession(name: "Private", startedAt: Date(), entries: [entry])
        owner.recommendationLog = .init(automaticAtStart: false, records: [record])
        let other = StrengthSession(name: "Private", startedAt: Date(),
                                    entries: [.init(exerciseID: UUID(), sets: [alien])])
        let sources = ProspectiveCounts.Sources(BackupDocument(createdAt: Date(), sessions: [owner, other]))
        #expect(sources.owningSets(record)[alien.id] == nil)
        #expect(sources.owningSets(record)[source.id]?.count == 1)
    }
}
