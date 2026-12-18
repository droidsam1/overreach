import AIExchange
import Domain
import Foundation

private struct PackageResult: Encodable {
    let isValid: Bool
    let issues: [String]
    let warnings: [String]
    let output: String?

    private enum CodingKeys: String, CodingKey {
        case isValid = "ok"
        case issues, warnings, output
    }
}

@main
enum OverreachCoach {
    static func main() {
        do {
            exit(try run(Array(CommandLine.arguments.dropFirst())))
        } catch {
            let failure = error as? CoachFailure ?? .output
            FileHandle.standardError.write(Data((failure.message + "\n").utf8))
            exit(failure.status)
        }
    }

    private struct ResultDocument<Value: Encodable>: Encodable {
        let format = "overreach.coach-result"
        let version = 1
        let source: String
        let result: Value
    }

    private struct Artifact: Encodable {
        let path: String
        let planVersion: Int
    }

    private static func run(_ arguments: [String]) throws -> Int32 {
        guard let command = arguments.first else { throw CoachFailure.usage }
        if command == "capabilities", arguments.count == 1 {
            try capabilities()
            return 0
        }
        if command == "package-plan" {
            return try packagePlan(Array(arguments.dropFirst()))
        }
        if command == "exercise-catalog", arguments.count == 1 {
            try emit(Array(Set(ExerciseCatalog.builtIn.flatMap(\.knownNames))).sorted())
            return 0
        }
        let options = try CoachOptions(command, arguments: Array(arguments.dropFirst()))
        if command == "schema" {
            let schema = options.planVersion == 1 ? PlanMessage.jsonSchemaV1 : PlanMessage.jsonSchema
            try writeJSON(try JSONSerialization.jsonObject(with: Data(schema.utf8)))
            return 0
        }
        guard let path = options.input else { throw CoachFailure.usage }
        let source = try CoachInput(CoachInput.read(path, limit: CoachInput.sourceLimit), kind: options.source)
        if command == "catalog" {
            let names = source.catalog.sorted()
            guard !names.isEmpty else { throw CoachFailure.missingCatalog }
            try emit(ResultDocument(source: source.fidelity, result: names))
            return 0
        }

        let calendar = options.calendar
        let day = try options.asOf.map { try CoachInput.day($0, calendar: calendar) }
            ?? source.defaultDay(calendar: calendar)
        if command == "report" {
            try emit(ResultDocument(source: source.fidelity, result: source.report(day: day, calendar: calendar)))
            return 0
        }
        let availability = try options.availability.map { try CoachAvailability.load($0, calendar: calendar) } ?? [:]
        let snapshot = try source.snapshot(day: day, calendar: calendar, availability: availability)
        try checkProjectionLimits(snapshot)
        if command == "current" {
            try emit(ResultDocument(source: source.fidelity, result: PlanImporter.currentPlan(snapshot: snapshot)))
            return 0
        }
        return try evaluate(options, source: source, snapshot: snapshot)
    }

    private static func packagePlan(_ arguments: [String]) throws -> Int32 {
        guard arguments.count == 4, arguments[0] == "--input", arguments[2] == "--output",
              URL(fileURLWithPath: arguments[3]).pathExtension == "overreach" else {
            throw CoachFailure.usage
        }
        let data = try CoachInput.read(arguments[1], limit: CoachInput.planLimit)
        guard let text = String(data: data, encoding: .utf8) else { throw CoachFailure.malformed }
        let message: PlanMessage
        switch PlanMessageReader.read(text) {
        case let .success(parsed): message = parsed
        case let .failure(failure):
            let failed = PlanImporter.failed(failure)
            try emit(PackageResult(isValid: false, issues: PlanImporter.explanations(for: failed.issues),
                                   warnings: [], output: nil))
            return 4
        }
        let day = CalendarDay(year: 2026, month: 1, day: 1)
        let planned = PlanImporter.plan(message, exercises: ExerciseCatalog.builtIn, routines: [], settings: [:],
                                        today: day, calendar: Calendar(identifier: .gregorian))
        let issues = PlanImporter.explanations(for: planned.issues)
        let warnings = PlanImporter.explanations(for: planned.warnings)
        guard planned.canImport else {
            try emit(PackageResult(isValid: false, issues: issues, warnings: warnings, output: nil))
            return 4
        }
        let artifactURL = URL(fileURLWithPath: arguments[3])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let canonicalData = try encoder.encode(message)
        guard !FileManager.default.fileExists(atPath: artifactURL.path) else { throw CoachFailure.output }
        do {
            try canonicalData.write(to: artifactURL, options: .withoutOverwriting)
            let written = try Data(contentsOf: artifactURL)
            guard written == canonicalData, case .success = PlanMessageReader.read(written) else {
                try? FileManager.default.removeItem(at: artifactURL)
                throw CoachFailure.output
            }
        } catch {
            try? FileManager.default.removeItem(at: artifactURL)
            throw CoachFailure.output
        }
        try emit(PackageResult(isValid: true, issues: [], warnings: warnings, output: artifactURL.path))
        return 0
    }

    private static func evaluate(
        _ options: CoachOptions, source: CoachInput, snapshot: PlanEvaluationSnapshot
    ) throws -> Int32 {
        guard let candidate = options.candidate else { throw CoachFailure.usage }
        let data = try CoachInput.read(candidate, limit: CoachInput.planLimit)
        guard let text = String(data: data, encoding: .utf8) else { throw CoachFailure.malformed }
        let evaluation = PlanImporter.evaluate(text, snapshot: snapshot)
        if let version = options.planVersion, let candidateVersion = evaluation.candidateVersion,
           candidateVersion > version {
            throw CoachFailure.unsupportedVersion
        }
        if let output = options.output, evaluation.canImport, let version = evaluation.candidateVersion {
            // The import artifact is a JSON document. Preserve the producer's identifiers and version verbatim.
            guard var message = try? JSONDecoder().decode(PlanMessage.self, from: data),
                  case let .success(parsed) = PlanMessageReader.read(text),
                  parsed.version == version else {
                throw CoachFailure.malformed
            }
            message.ignoredFields = parsed.ignoredFields
            guard message == parsed else { throw CoachFailure.malformed }
            try save(data, to: output, version: version)
            try emit(ResultDocument(source: source.fidelity, result: Artifact(path: output, planVersion: version)))
        } else {
            try emit(ResultDocument(source: source.fidelity, result: evaluation))
        }
        return evaluation.canImport ? 0 : 4
    }

    private static func checkProjectionLimits(_ snapshot: PlanEvaluationSnapshot) throws {
        let blocks = snapshot.profile?.declaredBlocks ?? []
        guard blocks.count <= 512, blocks.allSatisfy({ block in
            (0...520).contains(block.plannedWeeks ?? 0)
                && (0...520).contains(block.extendedWeeks)
                && block.plannedSessionsPerWeek <= 100
                && (block.maxSessionsPerWeek ?? 0) <= 100
        }) else { throw CoachFailure.incompletePlan }
    }

    private static func save(_ data: Data, to path: String, version: Int) throws {
        let file = URL(fileURLWithPath: path)
        let staged = file.deletingLastPathComponent().appendingPathComponent(".overreach-\(UUID().uuidString).tmp")
        let manager = FileManager.default
        do {
            try data.write(to: staged, options: .withoutOverwriting)
        } catch {
            throw CoachFailure.output
        }
        defer { try? manager.removeItem(at: staged) }
        do {
            try manager.moveItem(at: staged, to: file)
            let reopened = try CoachInput.read(path, limit: CoachInput.planLimit)
            guard reopened == data, case let .success(plan) = PlanMessageReader.read(reopened),
                  plan.version == version else { throw CoachFailure.output }
        } catch {
            throw CoachFailure.output
        }
    }

    private static func capabilities() throws {
        try writeJSON([
            "format": "overreach.coach-capabilities",
            "version": 1,
            "contextVersions": [ContextPack.currentVersion],
            "backupVersions": Array(1...BackupDocument.currentFormatVersion),
            "planVersions": Array(1...PlanMessage.currentVersion),
            "analysisVersion": AthleteAnalysis.currentVersion,
            "evaluationVersion": PlanEvaluation.currentVersion,
            "sourceLimitBytes": CoachInput.sourceLimit,
            "planLimitBytes": CoachInput.planLimit,
            "commands": CoachOptions.commands
        ])
    }

    private static func emit(_ value: some Encodable) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        try emitBytes(encoder.encode(value))
    }

    private static func writeJSON(_ value: Any) throws {
        try emitBytes(JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes]))
    }

    private static func emitBytes(_ data: Data) throws {
        var line = data
        line.append(10)
        try FileHandle.standardOutput.write(contentsOf: line)
    }
}
