import Analytics
import Foundation

final class EnvironmentalAssessmentStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String) {
        self.defaults = defaults
        self.key = key
    }

    func read() -> [String: RunEnvironmentalAssessment] {
        defaults.data(forKey: key).flatMap {
            try? JSONDecoder().decode([String: RunEnvironmentalAssessment].self, from: $0)
        } ?? [:]
    }

    func save(_ assessments: [String: RunEnvironmentalAssessment]) {
        var bounded: [String: RunEnvironmentalAssessment] = [:]
        for (key, value) in assessments.sorted(by: { $0.key < $1.key }) {
            guard bounded.count < 512 else { break }
            bounded[key] = value
        }
        guard let data = try? JSONEncoder().encode(bounded) else { return }
        defaults.set(data, forKey: key)
    }
}
