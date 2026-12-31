import Foundation
import HealthKit
@testable import HealthKitSource
import Testing

struct HealthKitAvailabilityTests {
    private func error(_ code: HKError.Code) -> NSError { NSError(domain: HKErrorDomain, code: code.rawValue) }

    @Test(arguments: [
        HKError.Code.errorHealthDataUnavailable, .errorHealthDataRestricted, .errorAuthorizationDenied
    ])
    func noHealthOnThisInstall(code: HKError.Code) {
        #expect(HealthKitMetricsSource.meansNoHealth(error(code)))
    }

    @Test func aLockedPhoneOrAnotherFailureMayWorkLater() {
        #expect(!HealthKitMetricsSource.meansNoHealth(error(.errorDatabaseInaccessible)))
        #expect(!HealthKitMetricsSource.meansNoHealth(error(.errorAuthorizationNotDetermined)))
        #expect(!HealthKitMetricsSource.meansNoHealth(NSError(domain: "other", code: 4)))
    }
}
