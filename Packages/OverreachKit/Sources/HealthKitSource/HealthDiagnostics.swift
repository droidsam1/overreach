import Domain
import Foundation
@preconcurrency import HealthKit

/// Records only fixed outcomes. An empty query cannot establish read authorization.
struct HealthDiagnostics: Sendable {
    let sink: any DiagnosticSink
    var isAvailable: @Sendable () -> Bool = { HKHealthStore.isHealthDataAvailable() }

    func run<T: Sendable>(
        _ operation: DiagnosticOperation,
        isEmpty: @Sendable (T) -> Bool = { _ in false },
        body: () async throws -> T
    ) async rethrows -> T {
        let attempt = DiagnosticAttempt(operation, sink: sink)
        let available = isAvailable()
        do {
            let result = try await body()
            let outcome: DiagnosticOutcome = !available ? .failed(reason: .unavailable)
                : isEmpty(result) ? .empty : .succeeded
            await attempt.finish(outcome)
            return result
        } catch {
            if error is CancellationError {
                await attempt.finish(.cancelled)
            } else {
                await attempt.finish(.failed(reason: Self.failure(error, operation: operation)))
            }
            throw error
        }
    }

    private static func failure(_ error: any Error, operation: DiagnosticOperation) -> DiagnosticFailure {
        let nsError = error as NSError
        if nsError.domain == HKErrorDomain {
            switch HKError.Code(rawValue: nsError.code) {
            case .errorHealthDataUnavailable, .errorHealthDataRestricted: return .unavailable
            case .errorAuthorizationDenied, .errorAuthorizationNotDetermined: return .permissionDenied
            default: break
            }
        }
        return operation == .healthWrite || operation == .healthDelete ? .persistence : .unknown
    }
}
