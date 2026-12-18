import AIExchange
import CoreFoundation
import Domain
import Foundation

enum CoachAvailability {
    static func load(
        _ path: String, calendar: Calendar
    ) throws -> [CalendarDay: PlanEvaluationSnapshot.Availability] {
        guard path != "-" else { throw CoachFailure.input }
        let data = try CoachInput.read(path, limit: CoachInput.planLimit)
        // Skip quoted strings when looking for trailing commas and non-integer number tokens.
        let tokens = #/"(?:[^"\\]|\\.)*"|(,[ \t\r\n]*[}\]]|[0-9][.eE])/#.matchingSemantics(.unicodeScalar)
        guard let text = String(data: data, encoding: .utf8),
              !text.matches(of: tokens).contains(where: { $0.output.1 != nil }),
              let document = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(document.keys) == ["format", "version", "weeks"],
              document["format"] as? String == "overreach.availability",
              integer(document["version"]) == 1,
              let weeks = document["weeks"] as? [[String: Any]] else {
            throw CoachFailure.malformed
        }
        var availability: [CalendarDay: PlanEvaluationSnapshot.Availability] = [:]
        for week in weeks {
            guard Set(week.keys) == ["weekStart", "strengthSlots", "runSlots"],
                  let weekStart = week["weekStart"] as? String,
                  let strength = integer(week["strengthSlots"]),
                  let run = integer(week["runSlots"]) else { throw CoachFailure.malformed }
            let day = try CoachInput.day(weekStart, calendar: calendar)
            guard availability[day] == nil else { throw CoachFailure.malformed }
            availability[day] = .init(strengthSlots: strength, runSlots: run)
        }
        return availability
    }

    private static func integer(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
              let integer = Int(exactly: number.doubleValue), (0...14).contains(integer) else { return nil }
        return integer
    }
}
