import Domain

/// A profile store where another screen writes right after the next read, to test interleaved changes.
public actor InterleavingProfiles: ProfileRepository {
    private var stored: AthleteProfile
    private var pendingWrite: (@Sendable (inout AthleteProfile) -> Void)?

    public init(_ profile: AthleteProfile = AthleteProfile()) { stored = profile }

    public func writeAfterNextRead(_ change: @escaping @Sendable (inout AthleteProfile) -> Void) {
        pendingWrite = change
    }

    public func profile() -> AthleteProfile {
        let read = stored
        pendingWrite?(&stored)
        pendingWrite = nil
        return read
    }

    public func save(_ profile: AthleteProfile) { stored = profile }

    public func updateProfile(_ change: @Sendable (inout AthleteProfile) throws -> Void) throws {
        var updated = stored
        try change(&updated)
        stored = updated
    }
}
