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
        var deniedHealthOperations = Set<DiagnosticOperation>()
        for event in events.reversed() {
            let age = now.timeIntervalSince(event.date)
            guard age <= maximumAge, age >= -clockTolerance, let data = try? encoder.encode(event) else { continue }
            // Background Health queries can repeat the same denial many times during a single screen load.
            if event.outcome == .failed(reason: .permissionDenied) {
                switch event.operation {
                case .healthRead, .healthWrite, .healthDelete, .healthAuthorization:
                    guard deniedHealthOperations.insert(event.operation).inserted else { continue }
                default: break
                }
            }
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

    /// `nil` when the file is not a journal. An entry this version cannot read (a case added later) is skipped.
    public static func decode(_ data: Data) -> [DiagnosticEvent]? {
        (try? JSONDecoder().decode([Entry].self, from: data))?.compactMap(\.event)
    }

    private struct Entry: Decodable {
        let event: DiagnosticEvent?
        init(from decoder: any Decoder) throws { event = try? DiagnosticEvent(from: decoder) }
    }
}
