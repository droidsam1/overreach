import Domain
import Foundation

extension HistoryModel {
    /// The credit line for the weather shown on a run, naming the active provider.
    public func weatherAttribution() async -> String {
        await weatherProvider().attributionTitle
    }

    public func weatherAttributionURL() async -> URL? {
        await weatherProvider().attributionURL
    }
}
