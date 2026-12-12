import Foundation

/// Finds an `overreach.plan` message in pasted text or a file: a fenced code block, the whole text, or the JSON
/// object inside it. Tolerant of text around the JSON, strict about the format and version.
public enum PlanMessageReader {
    public enum Failure: Error, Hashable, Sendable {
        /// No JSON object in the text.
        case noJSON
        /// JSON, but another format (e.g. the context pack). `nil` = no `format` field.
        case notAPlan(format: String?)
        /// Made for a newer app.
        case newerVersion(Int)
        case unsupportedVersion(Int)
        /// A plan whose JSON could not be read, with where (English, e.g. "routines[0].exercises should be a list").
        case invalid(String)
    }

    public static func read(_ text: String) -> Result<PlanMessage, Failure> {
        var firstFailure: Failure?
        for candidate in candidates(in: text) {
            switch read(candidate: candidate) {
            case let .success(message):
                return .success(message)
            case let .failure(failure):
                // A plan that failed explains more than a block that was not a plan at all.
                if case .notAPlan = failure, firstFailure != nil { continue }
                if firstFailure == nil || isAboutAPlan(failure) && !isAboutAPlan(firstFailure) {
                    firstFailure = failure
                }
            }
        }
        return .failure(firstFailure ?? .noJSON)
    }

    public static func read(_ data: Data) -> Result<PlanMessage, Failure> {
        guard let text = String(data: data, encoding: .utf8) else { return .failure(.noJSON) }
        return read(text)
    }

    // MARK: - Helpers

    private struct Envelope: Decodable {
        var format: String?
        var version: Int?
    }

    private static func isAboutAPlan(_ failure: Failure?) -> Bool {
        switch failure {
        case .newerVersion, .unsupportedVersion, .invalid: true
        default: false
        }
    }

    private static func read(candidate: String) -> Result<PlanMessage, Failure> {
        let data = Data(candidate.utf8)
        let decoder = JSONDecoder()
        let envelope: Envelope
        do {
            envelope = try decoder.decode(Envelope.self, from: data)
        } catch {
            guard candidate.hasPrefix("{") else { return .failure(.noJSON) }
            return .failure(.invalid(JSONSyntax.describeProblem(in: candidate) ?? describe(error)))
        }
        guard envelope.format == PlanMessage.formatName else { return .failure(.notAPlan(format: envelope.format)) }
        let version = envelope.version ?? 0
        guard version <= PlanMessage.currentVersion else { return .failure(.newerVersion(version)) }
        guard version >= 1 else { return .failure(.unsupportedVersion(version)) }
        do {
            let json = try? decoder.decode(JSONValue.self, from: data)
            let ignored = json.map { ignoredFields(in: $0, version: version) } ?? []
            let pairKeys: Set<String> = ["pairs", "pair", "pairID", "pairId", "groups", "supersets", "superset"]
            if let unsupported = ignored.first(where: { pairKeys.contains(String($0.split(separator: ".").last ?? "")) }
            ) {
                return .failure(.invalid("\(unsupported): paired sets are not supported by this plan version"))
            }
            let payload = version == 1 && ignored.contains(where: { $0.hasSuffix("].strengthWindows") })
                ? try removingStrengthWindows(from: data) : data
            var message = try decoder.decode(PlanMessage.self, from: payload)
            message.ignoredFields = ignored
            return .success(message)
        } catch {
            return .failure(.invalid(describe(error)))
        }
    }

    /// V1 treated this field as unknown regardless of its JSON type.
    private static func removingStrengthWindows(from data: Data) throws -> Data {
        guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              var blocks = root["blocks"] as? [[String: Any]] else { return data }
        for index in blocks.indices {
            blocks[index].removeValue(forKey: "strengthWindows")
        }
        root["blocks"] = blocks
        return try JSONSerialization.data(withJSONObject: root)
    }

    /// Paths of the fields the format does not read, e.g. `routines[0].reps`.
    static func ignoredFields(in json: JSONValue, version: Int = PlanMessage.currentVersion) -> [String] {
        var found: [String] = []
        unknown(in: json, kind: "plan", path: "", known: PlanMessage.fields(version: version), found: &found)
        return found
    }

    private static let children: [String: (kind: String, isList: Bool)] = [
        "routines": ("routine", true), "exerciseSettings": ("exerciseSettings", true), "scheme": ("scheme", false),
        "prescriptions": ("prescription", true), "blocks": ("block", true), "goal": ("goal", false),
        "running": ("runningGoal", false), "runs": ("run", true), "prescription": ("runPrescription", false),
        "strengthWindows": ("strengthWindow", true),
        "hold": ("hold", false), "runSessions": ("runSession", true), "weekAdjustments": ("weekAdjustment", true),
        "routineVariants": ("routineVariant", true),
    ]

    private static func unknown(
        in json: JSONValue, kind: String, path: String, known fieldsByKind: [String: Set<String>],
        found: inout [String]
    ) {
        guard case let .object(fields) = json, let known = fieldsByKind[kind] else { return }
        for key in fields.keys.sorted() {
            let keyPath = path.isEmpty ? key : "\(path).\(key)"
            guard known.contains(key) else {
                found.append(keyPath)
                continue
            }
            let child = kind == "routineVariant" && key == "exercises" ? ("exerciseOverride", true) : children[key]
            guard let (childKind, isList) = child, let value = fields[key] else { continue }
            if isList, case let .array(items) = value {
                for (index, item) in items.enumerated() {
                    unknown(in: item, kind: childKind, path: "\(keyPath)[\(index)]", known: fieldsByKind,
                            found: &found)
                }
            } else if !isList {
                unknown(in: value, kind: childKind, path: keyPath, known: fieldsByKind, found: &found)
            }
        }
    }

    /// Code blocks first, then the whole text, then from the first `{` to the last `}`.
    static func candidates(in text: String) -> [String] {
        var found: [String] = []
        let parts = text.components(separatedBy: "```")
        for (index, part) in parts.enumerated() where index % 2 == 1 {
            var block = Substring(part)
            if let newline = block.firstIndex(of: "\n"), !block[..<newline].contains("{") {
                block = block[block.index(after: newline)...]  // language tag, e.g. "json"
            }
            found.append(block.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        found.append(text.trimmingCharacters(in: .whitespacesAndNewlines))
        if let open = text.firstIndex(of: "{"), let close = text.lastIndex(of: "}"), open < close {
            found.append(String(text[open...close]))
        }
        var seen = Set<String>()
        return found.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    static func describe(_ error: any Error) -> String {
        guard let error = error as? DecodingError else { return "the JSON could not be read" }
        switch error {
        case let .typeMismatch(type, context):
            return "\(path(context.codingPath)) should be \(typeName(type))"
        case let .valueNotFound(type, context):
            return "\(path(context.codingPath)) is empty but should be \(typeName(type))"
        case let .keyNotFound(key, context):
            return "\(path(context.codingPath + [key])) is missing"
        case let .dataCorrupted(context):
            return context.codingPath.isEmpty ? "the JSON is not valid" : "\(path(context.codingPath)) is not valid"
        @unknown default:
            return "the JSON could not be read"
        }
    }

    private static func path(_ keys: [any CodingKey]) -> String {
        let text = keys.map { key in key.intValue.map { "[\($0)]" } ?? ".\(key.stringValue)" }.joined()
        return text.hasPrefix(".") ? String(text.dropFirst()) : (text.isEmpty ? "the JSON" : text)
    }

    private static func typeName(_ type: Any.Type) -> String {
        switch type {
        case is String.Type: "a text"
        case is Int.Type: "a whole number"
        case is Double.Type: "a number"
        case is Bool.Type: "true or false"
        default: String(describing: type).hasPrefix("Array") ? "a list" : "an object"
        }
    }
}
