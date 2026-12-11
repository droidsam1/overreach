/// An individual body-mass measurement in SI units, keyed by its local calendar day.
public struct BodyMassReading: Equatable, Sendable {
    public let day: CalendarDay
    public let kilograms: Double

    public init(day: CalendarDay, kilograms: Double) {
        self.day = day
        self.kilograms = kilograms
    }
}
