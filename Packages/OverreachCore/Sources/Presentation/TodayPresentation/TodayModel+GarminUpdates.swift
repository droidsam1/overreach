import Domain

extension TodayModel {
    /// Observe refreshed Garmin data while Today is visible.
    public func observeGarminUpdates() async {
        guard let updates = garmin as? any GarminDataUpdates else { return }
        let stream = await updates.updates()
        // Refresh after subscribing so a completion before registration cannot be missed.
        await load()
        for await _ in stream {
            if Task.isCancelled { return }
            await load()
        }
    }
}
