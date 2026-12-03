import Domain
import Foundation

extension PlannedRun.Purpose {
    public var displayName: String {
        switch self {
        case .easy: L10n.text("Easy run")
        case .intervals: L10n.text("Intervals")
        case .tempo: L10n.text("Tempo run")
        case .threshold: L10n.text("Threshold run")
        case .long: L10n.text("Long run")
        case .race: L10n.text("Race")
        case .rest: L10n.text("Rest day")
        }
    }
}

extension PlannedRun.IntensityBasis {
    public var displayName: String {
        switch self {
        case .pace: L10n.text("Pace")
        case .heartRateZone: L10n.text("Heart rate zone")
        case .perceivedEffort: L10n.text("Perceived effort")
        }
    }
}

extension PlannedRun.RacePriority {
    public var displayName: String {
        switch self {
        case .primary: L10n.text("Primary race")
        case .secondary: L10n.text("Secondary race")
        }
    }
}

extension PlannedRun {
    public func displayName(format: Format = Format()) -> String {
        [racePriority?.displayName ?? purpose.displayName, plannedTotals(format: format),
         prescription?.structureText(format: format), isOptional ? L10n.text("Optional") : nil]
            .compactMap { $0 }.joined(separator: " · ")
    }

    public func plannedTotals(format: Format) -> String? {
        var parts: [String] = []
        if let distanceMeters, distanceMeters > 0 {
            parts.append(format.number(Double(distanceMeters) / 1_000, maxFractionDigits: 3) + " km")
        }
        if let durationMinutes, durationMinutes > 0 { parts.append("\(durationMinutes) min") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

extension RunningGoal {
    public func displayName(format: Format = Format()) -> String {
        let distance = format.number(Double(distanceMeters) / 1_000, maxFractionDigits: 3)
        let name = baseName(distance: distance, format: format)
        return requiresContinuousRunning ? L10n.format("{1}, continuously", name) : name
    }

    private func baseName(distance: String, format: Format) -> String {
        switch (targetSeconds, aimsForPainFree) {
        case (let seconds?, true):
            L10n.format("Run {1} km in {2} without pain", distance, format.minutesAndSeconds(seconds))
        case (let seconds?, false):
            L10n.format("Run {1} km in {2}", distance, format.minutesAndSeconds(seconds))
        case (nil, true): L10n.format("Run {1} km without pain", distance)
        case (nil, false): L10n.format("Finish {1} km", distance)
        }
    }
}

extension PlannedRun.Prescription {
    /// Warm-up, repetitions with their recovery, and cool-down, e.g. "5 min warm-up · 6 × 1:00, 2:00 walk".
    public func structureText(format: Format = Format()) -> String? {
        var parts: [String] = []
        if let warmUpMinutes { parts.append(L10n.format("{1} min warm-up", warmUpMinutes)) }
        if let repetitions, let work = length(seconds: workSeconds, meters: workMeters, format: format) {
            if let rest = length(seconds: recoverySeconds, meters: recoveryMeters, format: format) {
                parts.append(L10n.format("{1} × {2}, {3}", repetitions, work, recoveryText(rest)))
            } else {
                parts.append(L10n.format("{1} × {2}", repetitions, work))
            }
        }
        if let coolDownMinutes { parts.append(L10n.format("{1} min cool-down", coolDownMinutes)) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func length(seconds: Int?, meters: Int?, format: Format) -> String? {
        if let meters { return format.number(Double(meters), maxFractionDigits: 0) + " m" }
        return seconds.map(format.minutesAndSeconds)
    }

    private func recoveryText(_ length: String) -> String {
        switch recovery {
        case .walk: L10n.format("{1} walk", length)
        case .jog: L10n.format("{1} jog", length)
        case .stand: L10n.format("{1} standing", length)
        case nil: L10n.format("{1} recovery", length)
        }
    }
}
