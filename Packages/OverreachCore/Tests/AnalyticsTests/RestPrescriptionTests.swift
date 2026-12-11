import Analytics
import Domain
import Testing

@Suite("Exercise-sensitive rest")
struct RestPrescriptionTests {
    @Test(arguments: [ExerciseProgressionProfile.primary, .deadlift, .compound, .unilateral,
                      .bodyweightStrength, .assistedBodyweight])
    func multiJoint(profile: ExerciseProgressionProfile) {
        let result = RestPrescription.resolve(focus: .hypertrophy, profile: profile)
        #expect(result.seconds == 120)
        #expect(result.basis == .multiJoint)
        #expect(result.evidence.level == .heuristic)
    }

    @Test func isolationAndAmbiguousProfiles() {
        #expect(RestPrescription.resolve(focus: nil, profile: .isolation).seconds == 90)
        for profile in [nil, .bodyweightAccessory, .highRepAccessory, .dynamicCore, .isometric, .power, .conditioning]
            as [ExerciseProgressionProfile?] {
            let result = RestPrescription.resolve(focus: .hypertrophy, profile: profile)
            #expect(result.seconds == 90)
            #expect(result.basis == .unknownProfile)
        }
    }

    @Test func otherFocusDefaultsAndExplicitRest() {
        for profile in ExerciseProgressionProfile.allCases {
            #expect(RestPrescription.resolve(focus: .strength, profile: profile).seconds == 180)
            #expect(RestPrescription.resolve(focus: .mixed, profile: profile).seconds == 120)
            #expect(RestPrescription.resolve(focus: .endurance, profile: profile).seconds == 30)
            let explicit = RestPrescription.resolve(focus: .strength, profile: profile, explicitRest: 45)
            #expect(explicit.seconds == 45)
            #expect(explicit.basis == .explicit)
        }
    }
}
