import AIExchange
import Domain
import Foundation
import Observation
import PresentationKit
import TrainingServices

/// What the app found in a plan the chat model proposed.
public struct ChatPlan: Equatable, Sendable {
    public let canImport: Bool
    /// Why it cannot be imported, in the user's language.
    public let issues: [String]
    /// Warnings and checks that could not run, in the user's language.
    public let warnings: [String]
    /// The next message asking the model to fix a rejected plan. English, for the model.
    public let correction: String?
}

/// Checks a plan from a chat reply with the ADR-0055 rules and hands an accepted one to the import preview
/// (ADR-0074). It has its own importer, so the preview opens over the chat. Saving stays in `PlanImportModel`.
@MainActor
@Observable
public final class ChatPlanner {
    public private(set) var isPreparingPreview = false
    public let importer: PlanImportModel
    private let workouts: any WorkoutRepository
    /// How far back runs are read for the running checks.
    private static let runHistoryDays = 182

    public init(importer: PlanImportModel, workouts: any WorkoutRepository) {
        self.importer = importer
        self.workouts = workouts
    }

    /// `nil` when the reply holds no plan and none was asked for.
    public func review(_ reply: String, requested: Bool) async -> ChatPlan? {
        let read = PlanMessageReader.read(reply)
        if case let .failure(failure) = read, !requested {
            switch failure {
            case .noJSON, .notAPlan: return nil
            // Prose with braces also reads as broken JSON; only a reply naming the format is a broken plan.
            case .newerVersion, .unsupportedVersion, .invalid:
                guard reply.contains(PlanMessage.formatName) else { return nil }
            }
        }
        guard let snapshot = try? await snapshot() else {
            return ChatPlan(canImport: false, issues: [Self.unreadableData], warnings: [], correction: nil)
        }
        let planned: PlanImport = switch read {
        case let .success(message):
            PlanImporter.plan(
                message, exercises: snapshot.exercises, routines: snapshot.routines, settings: snapshot.settings,
                profile: snapshot.profile, recentRuns: snapshot.runs ?? [], today: snapshot.today,
                calendar: snapshot.calendar
            )
        case let .failure(failure):
            PlanImporter.failed(failure)
        }
        let extra = Self.checks(reply, snapshot: snapshot)
        return ChatPlan(
            canImport: planned.canImport,
            issues: planned.issues.map(importer.text),
            warnings: planned.warnings.map(importer.text) + Self.notes(extra),
            correction: planned.canImport ? nil : Self.correction(
                PlanImporter.correctionPrompt(for: planned.issues, warnings: planned.warnings), extra
            )
        )
    }

    /// Opens the existing import preview, with the running checks added. Nothing is saved until the user confirms.
    public func preview(_ reply: String) async {
        guard !isPreparingPreview else { return }
        isPreparingPreview = true
        defer { isPreparingPreview = false }
        guard let snapshot = try? await snapshot() else {
            importer.errorMessage = Self.unreadableData
            return
        }
        // The chat owns a separate importer and explicitly selects which reply to review.
        importer.cancel()
        await importer.read(text: reply)
        let extra = Self.checks(reply, snapshot: snapshot)
        guard !extra.isEmpty, var preview = importer.preview else { return }
        preview.warnings += Self.notes(extra)
        preview.correction = Self.correction(preview.correction ?? PlanImporter.correctionPrompt(for: []), extra)
        importer.preview = preview
    }

    /// Drops the preview and the messages of an earlier conversation.
    func clear() {
        importer.cancel()
        importer.resultMessage = nil
        importer.errorMessage = nil
    }

    /// Each check once, followed by the evidence disclaimer when there is any.
    private static func notes(_ checks: [Check]) -> [String] {
        var seen = Set<String>()
        let texts = checks.map(\.text).filter { seen.insert($0).inserted }
        return texts.isEmpty ? [] : texts + [HealthAdviceText.disclaimer]
    }

    private static var unreadableData: String {
        L10n.text("Could not check this plan against your data. Try again.")
    }

    private static func correction(_ prompt: String, _ extra: [Check]) -> String {
        ([prompt] + extra.map { "- " + $0.correction }).joined(separator: "\n")
    }

    private struct Check {
        let text: String
        let correction: String
    }

    /// The evaluation's checks beyond the importer's own warnings.
    private static func checks(_ reply: String, snapshot: PlanEvaluationSnapshot) -> [Check] {
        PlanImporter.evaluate(reply, snapshot: snapshot).warnings.compactMap { diagnostic in
            text(of: diagnostic).map { Check(text: $0, correction: diagnostic.correction) }
        }
    }

    private static var checkTexts: [String: String] {
        [
        "continuousRunIncrease":
            L10n.text("A continuous run is longer than your recent runs support. Shorten it or add walk breaks."),
        "continuousRunUnavailable":
            L10n.text("Continuous running was not checked: no recent run shows how far you run without walking."),
        "runDayClash":
            L10n.text("A day has two required runs, or a run on a rest day."),
        "runHardSessions":
            L10n.text("A week has more than two hard runs."),
        "runHardShare":
            L10n.text("A week has a large share of hard running."),
        "runLongShare":
            L10n.text("The long run is a large share of a week’s running."),
        "runLongLength":
            L10n.text("A long run is longer than about 150 minutes."),
        "runWeeklyIncrease":
            L10n.text("Weekly running time rises quickly."),
        "runTaper":
            L10n.text("Running volume does not drop before the race."),
        "runDurationsMissing":
            L10n.text("Some running checks could not run: runs have no duration."),
        "runGoalFarBeyond":
            L10n.text("The running goal is far beyond your recent running."),
        "postMarathonReturn":
            L10n.text("Running or leg strength may come too soon after your marathon. Rest or walk; "
                + "if you had pain or feel ill, rest. "
                + "Run easy only if you move normally and soreness is settling."),
        ]
    }

    private static func text(of diagnostic: PlanEvaluation.Diagnostic) -> String? {
        let sentence = checkTexts[diagnostic.code]
        guard let sentence else { return nil }
        // Paths of dated checks end in the day, as in `schedule[2027-01-04]`.
        guard diagnostic.path.hasPrefix("schedule["), diagnostic.path.hasSuffix("]") else { return sentence }
        return String(diagnostic.path.dropFirst("schedule[".count).dropLast()) + ": " + sentence
    }

    private func snapshot() async throws -> PlanEvaluationSnapshot {
        let now = importer.clock()
        var runs: [RunActivity]?
        var covered = false
        if !importer.runSources.isEmpty {
            let start = now.addingTimeInterval(-Double(Self.runHistoryDays) * 86_400)
            let reading = await SourceReader(sources: importer.runSources).readRuns(from: start, to: now)
            if reading.didRead {
                runs = reading.activities
                covered = !reading.failed
            }
        }
        return PlanEvaluationSnapshot(
            today: CalendarDay(now, calendar: importer.calendar), calendar: importer.calendar,
            exercises: try await importer.exercises.allExercises(),
            routines: try await importer.routines.allRoutines(),
            settings: try await importer.progression.allProgressionSettings(),
            profile: try await importer.profiles?.profile(), runs: runs,
            strengthSessions: try await workouts.completeSessions(from: .distantPast, to: .distantFuture),
            coversPreviousRunningWeek: covered
        )
    }
}
