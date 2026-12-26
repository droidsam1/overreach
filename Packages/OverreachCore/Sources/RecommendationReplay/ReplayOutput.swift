import Domain
import Foundation

/// The saved output of another replay, accepted only when every line has its expected aggregate shape, so that a
/// wrong file (a backup, a list of sleep windows) is never copied into the report.
enum ReplayOutput: CaseIterable {
    case muscleBalance, circadian

    var title: String {
        switch self {
        case .muscleBalance: "Muscle-balance replay"
        case .circadian: "Circadian replay"
        }
    }

    private var header: String {
        switch self {
        case .muscleBalance: "rule,participants_flagged,participants_assessed,weeks_flagged,weeks_assessed"
        case .circadian:
            "window,nights,sessions,sri,midpoint_sd_min,weekend_shift_min,training_sd_min,"
                + "effort_assessed,hard,near_bed,irregular_sleep,midpoint_fallback,"
                + "weekend_shift,variable_training,late_hard"
        }
    }

    struct Malformed: Error {}

    /// The CSV lines. Windows PowerShell saves redirected output as UTF-16.
    func lines(of data: Data) throws -> [String] {
        let isUTF16 = data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF])
        guard var text = String(data: data, encoding: isUTF16 ? .utf16 : .utf8) else { throw Malformed() }
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        guard lines.first == header, lines.dropFirst().allSatisfy(isRow) else { throw Malformed() }
        return lines
    }

    private func isRow(_ line: String) -> Bool {
        var values = line.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        guard values.count == header.split(separator: ",").count else { return false }
        if self == .muscleBalance {
            let rules = MuscleBalanceFinding.Rule.allCases.map(\.rawValue)
            guard rules.contains(values.removeFirst()) else { return false }
        }
        return values.allSatisfy { $0.isEmpty || $0.wholeMatch(of: /-?\d{1,6}(\.\d{1,2})?/) != nil }
    }
}
