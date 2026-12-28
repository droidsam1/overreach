import Foundation

/// The bounds and file format of the diagnostic journal: a JSON array, at most 7 days and 256 KiB (ADR-0076).
public enum DiagnosticRetention {
    public static let maximumAge: TimeInterval = 7 * 86_400
    public static let maximumBytes = 256 * 1024
    /// Events dated further ahead than this come from a wrong clock and would outlive the age limit.
    static let clockTolerance: TimeInterval = 86_400

    /// The newest events that fit both bounds, in the order given, with their encoded file.
    public static func bounded(
        _ events: [DiagnosticEvent], now: Date, maximumBytes: Int = maximumBytes
    ) -> (events: [DiagnosticEvent], data: Data) {
        let encoder = JSONEncoder()
        var kept: [DiagnosticEvent] = []
        var encoded: [Data] = []
        var size = 2  // the brackets
        let eligible = events.filter {
            let age = now.timeIntervalSince($0.date)
            return age <= maximumAge && age >= -clockTolerance
        }
        let latest = latestHealthDenials(in: eligible)
        for index in eligible.indices.reversed() {
            let event = eligible[index]
            if event.outcome == .failed(reason: .permissionDenied),
               let newest = latest[event.operation], newest != index { continue }
            guard let data = try? encoder.encode(event) else { continue }
            let added = data.count + (encoded.isEmpty ? 0 : 1)  // the comma
            guard size + added <= maximumBytes else { break }
            size += added
            kept.append(event)
            encoded.append(data)
        }
        var file = Data("[".utf8)
        file.append(contentsOf: encoded.reversed().joined(separator: Data(",".utf8)))
        file.append(Data("]".utf8))
        return (kept.reversed(), file)
    }

    /// Health queries can finish out of order. Resolve ties by arrival and preserve all other events in place.
    private static func latestHealthDenials(in events: [DiagnosticEvent]) -> [DiagnosticOperation: Int] {
        var latest: [DiagnosticOperation: Int] = [:]
        for (index, event) in events.enumerated() where event.outcome == .failed(reason: .permissionDenied) {
            switch event.operation {
            case .healthRead, .healthWrite, .healthDelete, .healthAuthorization:
                if let previous = latest[event.operation], events[previous].date > event.date { continue }
                latest[event.operation] = index
            default: break
            }
        }
        return latest
    }

    /// `nil` when the file is not a journal. An entry this version cannot read (a case added later) is skipped.
    public static func decode(_ data: Data) -> [DiagnosticEvent]? {
        (try? JSONDecoder().decode([Entry].self, from: data))?.compactMap(\.event)
    }

    private struct Entry: Decodable {
        let event: DiagnosticEvent?
        init(from decoder: any Decoder) throws { event = try? DiagnosticEvent(from: decoder) }
    }
}
