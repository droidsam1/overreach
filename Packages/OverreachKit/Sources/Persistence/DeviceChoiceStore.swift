import Foundation

/// Stores one device-local Codable value using the existing JSON data format.
/// An unreadable value is retained until explicitly removed.
public struct DeviceChoiceStore<Value: Codable>: @unchecked Sendable {
    public enum Format: Sendable { case json, defaults }

    private let format: Format
    private let defaults: UserDefaults
    private let key: String

    public init(defaults: UserDefaults = .standard, key: String, format: Format = .json) {
        self.format = format
        self.defaults = defaults
        self.key = key
    }

    public func read() -> Value? {
        if format == .defaults { return defaults.object(forKey: key) as? Value }
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    @discardableResult
    public func save(_ value: Value) -> Bool {
        if defaults.object(forKey: key) != nil, read() == nil { return false }
        if format == .defaults {
            defaults.set(value, forKey: key)
            return true
        }
        guard let data = try? JSONEncoder().encode(value) else { return false }
        defaults.set(data, forKey: key)
        return true
    }

    public func remove() {
        defaults.removeObject(forKey: key)
    }
}
