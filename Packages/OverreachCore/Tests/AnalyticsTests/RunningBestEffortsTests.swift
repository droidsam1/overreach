import Analytics
import Domain
import Foundation
import Testing

@Suite("Running best efforts from training")
struct RunningBestEffortsTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        return calendar
    }()
    private let today = CalendarDay(year: 2026, month: 11, day: 20)

    /// One part of a synthetic run: `seconds` at `speed` metres per second, climbing `grade` percent.
    private struct Part {
        var seconds: Int
        var speed: Double
        var grade: Double = 0
        /// No samples at all for this part (the recorder paused).
        var gap = false
    }

    private func run(
        daysAgo: Int = 1, id: String = "run", laps: [RunLap]? = nil, meters: Double = 5_000
    ) -> RunActivity {
        let start = today.adding(days: -daysAgo, calendar: calendar).startDate(in: calendar)
            .addingTimeInterval(7 * 3_600)
        return RunActivity(id: id, source: .garmin, startedAt: start, durationSeconds: 1_800, distanceMeters: meters,
                           laps: laps)
    }

    private func track(_ parts: [Part], for run: RunActivity) -> RunningTrack {
        var samples: [RunningTrack.Sample] = []
        var second = 0
        var meters = 0.0
        var altitude = 100.0
        samples.append(sample(run, second, meters, altitude))
        for part in parts {
            for _ in 0..<part.seconds {
                second += 1
                meters += part.speed
                altitude += part.speed * part.grade / 100
                if !part.gap { samples.append(sample(run, second, meters, altitude)) }
            }
        }
        return RunningTrack(samples: samples)
    }

    private func sample(
        _ run: RunActivity, _ second: Int, _ meters: Double, _ altitude: Double
    ) -> RunningTrack.Sample {
        RunningTrack.Sample(date: run.startedAt.addingTimeInterval(Double(second)), distanceMeters: meters,
                            altitudeMeters: altitude)
    }

    private func curve(_ runs: [RunActivity], _ tracks: [String: RunningTrack]) -> [RunningBestEfforts.Effort] {
        RunningBestEfforts.curve(runs: runs, tracks: tracks, today: today, calendar: calendar)
    }

    private func effort(
        _ span: RunningBestEfforts.Span, in efforts: [RunningBestEfforts.Effort]
    ) -> RunningBestEfforts.Effort? {
        efforts.first { $0.span == span }
    }

    @Test func steadyRunGivesItsPaceForEveryCoveredSpan() throws {
        let steady = run()
        let efforts = curve([steady], [steady.id: track([Part(seconds: 1_800, speed: 4)], for: steady)])
        let kilometre = try #require(effort(.meters(1_000), in: efforts))
        #expect(abs(kilometre.seconds - 250) < 0.01)
        #expect(kilometre.basis == .track)
        let twelve = try #require(effort(.seconds(720), in: efforts))
        #expect(abs(twelve.distanceMeters - 2_880) < 0.01)
        #expect(effort(.seconds(1_800), in: efforts) != nil)
        // 7.2 km run: no 10 km effort, and the spans keep the settings' order.
        #expect(effort(.meters(10_000), in: efforts) == nil)
        #expect(efforts.map(\.span).first == .meters(400))
        #expect(efforts.map(\.span).last == .seconds(1_800))
    }

    @Test func intervalsSetTheShortEffortsAndTheEasyRunTheLongOnes() throws {
        let session = run()
        let repeats = (0..<5).flatMap { _ in [Part(seconds: 180, speed: 5), Part(seconds: 120, speed: 2.5)] }
        let parts = [Part(seconds: 600, speed: 3)] + repeats + [Part(seconds: 600, speed: 3)]
        let efforts = curve([session], [session.id: track(parts, for: session)])
        let three = try #require(effort(.seconds(180), in: efforts))
        #expect(abs(three.distanceMeters - 900) < 0.01)
        // 900 m of the first repeat plus the last 100 m of the warm-up, faster than any recovery jog.
        let kilometre = try #require(effort(.meters(1_000), in: efforts))
        #expect(abs(kilometre.seconds - (180 + 100 / 3)) < 0.01)
        let thirty = try #require(effort(.seconds(1_800), in: efforts))
        #expect(thirty.paceSecondsPerKm > 250)
    }

    @Test func aPauseSplitsTheRun() throws {
        let paused = run(id: "gap")
        let gap = track([Part(seconds: 600, speed: 4), Part(seconds: 120, speed: 0, gap: true),
                         Part(seconds: 600, speed: 4)], for: paused)
        let gapEfforts = curve([paused], [paused.id: gap])
        #expect(effort(.seconds(480), in: gapEfforts) != nil)
        #expect(effort(.seconds(720), in: gapEfforts) == nil)

        let standing = run(id: "stand")
        let stop = track([Part(seconds: 600, speed: 4), Part(seconds: 30, speed: 0), Part(seconds: 600, speed: 4)],
                         for: standing)
        #expect(effort(.seconds(720), in: curve([standing], [standing.id: stop])) == nil)

        // The timer stopped for two minutes while the samples kept coming.
        let timer = run(id: "timer")
        let samples = track([Part(seconds: 1_200, speed: 4)], for: timer).samples
        let boundaries = [
            RunningTrack.Boundary(date: timer.startedAt, kind: .timerStart),
            RunningTrack.Boundary(date: timer.startedAt.addingTimeInterval(600), kind: .timerStop),
            RunningTrack.Boundary(date: timer.startedAt.addingTimeInterval(720), kind: .timerStart),
        ]
        let timed = curve([timer], [timer.id: RunningTrack(samples: samples, boundaries: boundaries)])
        #expect(effort(.seconds(480), in: timed) != nil)
        #expect(effort(.seconds(720), in: timed) == nil)
    }

    @Test func downhillWindowsAreSkipped() throws {
        let hill = run()
        let parts = [Part(seconds: 300, speed: 3), Part(seconds: 600, speed: 4.5, grade: -2)]
        let efforts = curve([hill], [hill.id: track(parts, for: hill)])
        // The slope drops 20 m/km, so an 800 m window may hold at most 400 m of it to stay within 10 m/km.
        let eight = try #require(effort(.meters(800), in: efforts))
        #expect(abs(eight.seconds - (400 / 3 + 400 / 4.5)) < 0.5)
        #expect(effort(.seconds(720), in: efforts) == nil)
    }

    @Test func aGPSJumpIsNotAFastEffort() throws {
        let noisy = run()
        var samples = track([Part(seconds: 600, speed: 3)], for: noisy).samples
        let jumped = samples[300]
        samples[300] = RunningTrack.Sample(date: jumped.date, distanceMeters: (jumped.distanceMeters ?? 0) + 250,
                                           altitudeMeters: jumped.altitudeMeters)
        let efforts = curve([noisy], [noisy.id: RunningTrack(samples: samples)])
        let quarter = try #require(effort(.meters(400), in: efforts))
        #expect(abs(quarter.seconds - 400 / 3) < 0.01)
    }

    @Test func onlyTheLastSixWeeksCount() {
        let old = run(daysAgo: 43, id: "old")
        let recent = run(daysAgo: 42, id: "recent")
        let tracks = [old.id: track([Part(seconds: 600, speed: 5)], for: old),
                      recent.id: track([Part(seconds: 600, speed: 3)], for: recent)]
        let efforts = curve([old, recent], tracks)
        #expect(!efforts.isEmpty)
        #expect(efforts.allSatisfy { $0.run.id == recent.id })
    }

    @Test func lapsStandInWhenThereIsNoTrack() throws {
        func lap(_ seconds: Double, elapsed: Double? = nil) -> RunLap {
            RunLap(distanceMeters: 1_000, durationSeconds: seconds, elapsedSeconds: elapsed)
        }
        let lapped = run(laps: [lap(300), lap(280), lap(290, elapsed: 400), lap(270)])
        let efforts = curve([lapped], [:])
        let kilometre = try #require(effort(.meters(1_000), in: efforts))
        #expect(kilometre.seconds == 270)
        #expect(kilometre.basis == .laps)
        // The third lap had a pause, so no 2 km window crosses it.
        let two = try #require(effort(.meters(2_000), in: efforts))
        #expect(two.seconds == 580)
        #expect(effort(.meters(3_000), in: efforts) == nil)
        #expect(effort(.seconds(180), in: efforts) == nil)
    }

    @Test(arguments: [
        // File, fastest kilometre (s), distance in 12 minutes (m): the reference is a plain window over the records.
        ("run-then-walk-laps", 300.0...315.0, 2_150.0...2_280.0),
        ("run-walk-run-laps", 295.0...315.0, 2_150.0...2_230.0),
    ])
    func recordedGarminRuns(name: String, kilometre: ClosedRange<Double>, twelve: ClosedRange<Double>) throws {
        let recorded = run()
        let efforts = curve([recorded], [recorded.id: try garminTrack(name, for: recorded)])
        let fastest = try #require(effort(.meters(1_000), in: efforts))
        #expect(kilometre.contains(fastest.seconds))
        let twelveMinutes = try #require(effort(.seconds(720), in: efforts))
        #expect(twelve.contains(twelveMinutes.distanceMeters))
        // Both runs end in a walk with stops, so 30 minutes of continuous effort never fit.
        #expect(effort(.seconds(1_800), in: efforts) == nil)
    }

    /// An anonymised Garmin recording from `scripts/fixtures/run-walk` (run-walk-recordings skill).
    private func garminTrack(_ name: String, for run: RunActivity) throws -> RunningTrack {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("scripts/fixtures/run-walk/\(name).json")
        let example = try JSONDecoder().decode(GarminExample.self, from: Data(contentsOf: url))
        let records = example.records
        let samples = records.seconds.indices.map { index in
            RunningTrack.Sample(
                date: run.startedAt.addingTimeInterval(records.seconds[index]),
                distanceMeters: records.distance[index], speedMetersPerSecond: records.speed[index],
                altitudeMeters: records.altitude[index]
            )
        }
        let boundaries = example.events.map { event in
            RunningTrack.Boundary(date: run.startedAt.addingTimeInterval(event.second),
                                  kind: event.type == "start" ? .timerStart : .timerStop)
        }
        return RunningTrack(samples: samples, boundaries: boundaries)
    }
}

/// The parts of an anonymised run/walk example (`scripts/fit-run-walk.py extract`) these tests read.
private struct GarminExample: Decodable {
    let events: [GarminEvent]
    let records: GarminRecords
}

private struct GarminEvent: Decodable {
    enum CodingKeys: String, CodingKey { case second = "t", type }
    let second: Double
    let type: String
}

private struct GarminRecords: Decodable {
    enum CodingKeys: String, CodingKey { case seconds = "t", distance, speed, altitude }
    let seconds: [Double]
    let distance: [Double?]
    let speed: [Double?]
    let altitude: [Double?]
}
