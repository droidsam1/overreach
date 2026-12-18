import AIExchange
import Foundation

struct CoachOptions {
    static let commands = [
        "capabilities",
        "schema [--plan-version 1|2]",
        "package-plan --input FILE --output FILE.overreach",
        "exercise-catalog",
        "catalog --input FILE [--source context|backup]",
        "current --input FILE [source and calendar options]",
        "report --input FILE [source and calendar options]",
        "simulate --input FILE --candidate FILE [--availability FILE] [source and calendar options]",
        "compare --input FILE --candidate FILE [--availability FILE] [source and calendar options]",
        "validate --input FILE --candidate FILE [--plan-version N] [--availability FILE] [source and calendar options]",
        "export --input FILE --candidate FILE --output FILE --plan-version N " +
            "[--availability FILE] [source and calendar options]"
    ]

    private let values: [String: String]
    let calendar: Calendar
    let planVersion: Int?

    var input: String? { values["--input"] }
    var availability: String? { values["--availability"] }
    var candidate: String? { values["--candidate"] }
    var output: String? { values["--output"] }
    var source: String { values["--source"] ?? "context" }
    var asOf: String? { values["--as-of"] }

    init(_ command: String, arguments: [String]) throws {
        let allowed = try Self.allowedOptions(for: command)
        var values: [String: String] = [:]
        guard arguments.count.isMultiple(of: 2) else { throw CoachFailure.usage }
        for index in stride(from: 0, to: arguments.count, by: 2) {
            let option = arguments[index]
            let value = arguments[index + 1]
            guard allowed.contains(option), values[option] == nil, !value.isEmpty,
                  !value.hasPrefix("--") else { throw CoachFailure.usage }
            values[option] = value
        }
        let candidate = values["--candidate"]
        let output = values["--output"]
        guard ["context", "backup"].contains(values["--source"] ?? "context"),
              !(values["--input"] == "-" && candidate == "-"),
              !allowed.contains("--candidate") || candidate != nil,
              command != "export" || (output != nil && output != "-" && values["--plan-version"] != nil),
              let zone = TimeZone(identifier: values["--time-zone"] ?? "UTC"),
              let weekday = Int(values["--week-start"] ?? "2"), (1...7).contains(weekday) else {
            throw CoachFailure.usage
        }
        if let value = values["--plan-version"] {
            guard let version = Int(value), (1...PlanMessage.currentVersion).contains(version) else {
                throw CoachFailure.unsupportedVersion
            }
            planVersion = version
        } else {
            planVersion = nil
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        calendar.firstWeekday = weekday
        self.calendar = calendar
        self.values = values
    }

    private static func allowedOptions(for command: String) throws -> Set<String> {
        let source: Set<String> = ["--input", "--source"]
        let calendar = source.union(["--as-of", "--time-zone", "--week-start"])
        let evaluation = calendar.union(["--candidate", "--availability"])
        switch command {
        case "schema": return ["--plan-version"]
        case "catalog": return source
        case "report", "current": return calendar
        case "simulate", "compare": return evaluation
        case "validate": return evaluation.union(["--plan-version"])
        case "export": return evaluation.union(["--output", "--plan-version"])
        default: throw CoachFailure.usage
        }
    }
}
