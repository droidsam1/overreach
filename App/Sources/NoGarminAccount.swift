import Domain

/// Stands in when the app runs without Garmin (previews, tests): nothing is connected.
struct NoGarminAccount: GarminAccount {
    func connection() async -> GarminConnectionInfo? { nil }
    func connect(key: String, lifetime: GarminKeyLifetime) async throws(GarminAccountError) {
        throw .garminUnavailable
    }
    func sync(
        progress: @escaping @Sendable (GarminSyncProgress) -> Void
    ) async throws(GarminAccountError) -> GarminSyncSummary {
        throw .notConnected
    }
    func disconnect() async {}
}
