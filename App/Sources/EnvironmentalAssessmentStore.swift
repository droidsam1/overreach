import Analytics
import Foundation
import Persistence

final class EnvironmentalAssessmentStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String) {
        self.defaults = defaults
        self.key = key
    }

    func read() -> [String: RunEnvironmentalAssessment] {
        DeviceChoiceStore<[String: RunEnvironmentalAssessment]>(defaults: defaults, key: key).read() ?? [:]
    }

    func save(_ assessments: [String: RunEnvironmentalAssessment]) {
        var bounded: [String: RunEnvironmentalAssessment] = [:]
        for (key, value) in assessments.sorted(by: { $0.key < $1.key }) {
            guard bounded.count < 512 else { break }
            bounded[key] = value
        }
        DeviceChoiceStore<[String: RunEnvironmentalAssessment]>(defaults: defaults, key: key).save(bounded)
    }
}
