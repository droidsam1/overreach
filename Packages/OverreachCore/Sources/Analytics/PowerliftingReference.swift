import Domain
import Foundation

/// Optional descriptive ranges from judged, unequipped drug-tested powerlifting meet results.
/// Values are adapted from Tables 3 and 4 of van den Hoek et al. (2024), CC BY 4.0:
/// https://doi.org/10.1016/j.jsams.2024.07.005
public enum PowerliftingReference {
    public static let sourceTitle =
        "van den Hoek, Beaumont, van den Hoek et al. (2024), Tables 3–4, "
            + "Journal of Science and Medicine in Sport 27:734–742"
    public static let sourceDOI = "https://doi.org/10.1016/j.jsams.2024.07.005"
    public static let licenseTitle = "Creative Commons Attribution 4.0 International (CC BY 4.0)"
    public static let licenseURL = "https://creativecommons.org/licenses/by/4.0/"
    public static let sourcePeriod = 1968...2022
    public static let geography = "15 testing federations across five world regions"

    public enum Category: String, CaseIterable, Sendable {
        case female, male
    }

    public enum Lift: String, CaseIterable, Sendable {
        case squat, benchPress, deadlift

        public var catalogExerciseID: UUID? {
            ExerciseCatalog.builtIn.first { ExerciseCatalog.englishName(of: $0.id) == exerciseName }?.id
        }

        fileprivate var exerciseName: String {
            switch self {
            case .squat: return "Squat (Barbell)"
            case .benchPress: return "Bench Press (Barbell)"
            case .deadlift: return "Deadlift (Barbell)"
            }
        }
    }

    public enum AgeBand: String, CaseIterable, Sendable {
        case years18To35, years36To59, years60To79

        public var title: String {
            switch self {
            case .years18To35: "18–35"
            case .years36To59: "36–59"
            case .years60To79: "60–79"
            }
        }
    }

    public struct Boundary: Equatable, Sendable {
        /// Published cut point as a multiple of same-meet body mass.
        public let value: Double
        /// Published 95% confidence interval for the cut point.
        public let confidenceLower: Double
        public let confidenceUpper: Double

        fileprivate init(_ value: Double, _ confidenceLower: Double, _ confidenceUpper: Double) {
            self.value = value
            self.confidenceLower = confidenceLower
            self.confidenceUpper = confidenceUpper
        }
    }

    public struct Cell: Equatable, Sendable {
        public let category: Category
        public let ageBand: AgeBand
        public let lift: Lift
        public let sampleCount: Int
        public let p20: Boundary
        public let p80: Boundary

        fileprivate init(
            _ category: Category, _ ageBand: AgeBand, _ lift: Lift, _ sampleCount: Int,
            _ p20: Boundary, _ p80: Boundary
        ) {
            self.category = category
            self.ageBand = ageBand
            self.lift = lift
            self.sampleCount = sampleCount
            self.p20 = p20
            self.p80 = p80
        }
    }

    public struct MeetResult: Sendable {
        public let exerciseID: UUID
        public let reps: Int
        public let load: Double?
        public let loadUnit: WeightUnit
        public let sameMeetBodyMass: Double?
        public let bodyMassUnit: WeightUnit
        public let ageAtMeet: Int?
        /// The athlete chooses a source category for this comparison. It is never read from AthleteProfile.
        public let category: Category?
        public let categoryDeclined: Bool
        public let meetYear: Int
        public let confirmsTestedUnequippedCategory: Bool
        public let confirmsSuccessfulHeaviestJudgedAttempt: Bool

        public init(
            exerciseID: UUID, reps: Int, load: Double?, loadUnit: WeightUnit,
            sameMeetBodyMass: Double?, bodyMassUnit: WeightUnit, ageAtMeet: Int?, category: Category?,
            categoryDeclined: Bool = false, meetYear: Int, confirmsTestedUnequippedCategory: Bool,
            confirmsSuccessfulHeaviestJudgedAttempt: Bool
        ) {
            self.exerciseID = exerciseID
            self.reps = reps
            self.load = load
            self.loadUnit = loadUnit
            self.sameMeetBodyMass = sameMeetBodyMass
            self.bodyMassUnit = bodyMassUnit
            self.ageAtMeet = ageAtMeet
            self.category = category
            self.categoryDeclined = categoryDeclined
            self.meetYear = meetYear
            self.confirmsTestedUnequippedCategory = confirmsTestedUnequippedCategory
            self.confirmsSuccessfulHeaviestJudgedAttempt = confirmsSuccessfulHeaviestJudgedAttempt
        }
    }

    public enum UnavailableReason: Equatable, Sendable {
        case categoryNotSelected
        case categoryDeclined
        case ageMissing
        case ageUnsupported
        case meetYearUnsupported
        case exerciseUnsupported
        case notSingle
        case loadMissing
        case loadInvalid
        case bodyMassMissing
        case bodyMassInvalid
        case ratioInvalid
        case meetNotConfirmed
        case sourceCellMissing
        case sourceBoundsInvalid
    }

    public enum Position: Equatable, Sendable {
        case nearBoundary
        case withinRange
        case belowRange
        case aboveRange
    }

    public struct Comparison: Equatable, Sendable {
        public let cell: Cell
        public let ratio: Double
        public let position: Position
    }

    public enum Assessment: Equatable, Sendable {
        case available(Comparison)
        case unavailable(UnavailableReason)
    }

    private struct Stratum {
        let category: Category
        let ageBand: AgeBand
        let lift: Lift
    }

    private enum Resolution<Value> {
        case valid(Value)
        case unavailable(UnavailableReason)

        var value: Value? {
            guard case let .valid(value) = self else { return nil }
            return value
        }

        var reason: UnavailableReason? {
            guard case let .unavailable(reason) = self else { return nil }
            return reason
        }
    }

    /// Published entry counts are by lift. The selected display range is P20–P80, with both source CIs retained.
    /// Male bench press, ages 36–59, is deliberately withheld: the source prints P20=1.26 with CI 1.29–1.27.
    /// That reversed interval is retained below for auditability and rejected by validation, without correction.
    public static let cells: [Cell] = [
        Cell(.female, .years18To35, .squat, 127_378, Boundary(1.40, 1.39, 1.40), Boundary(2.07, 2.06, 2.07)),
        Cell(.female, .years36To59, .squat, 56_986, Boundary(1.17, 1.17, 1.18), Boundary(1.85, 1.85, 1.86)),
        Cell(.female, .years60To79, .squat, 6_191, Boundary(0.87, 0.85, 0.89), Boundary(1.48, 1.47, 1.50)),
        Cell(.female, .years18To35, .benchPress, 103_984, Boundary(0.77, 0.76, 0.77), Boundary(1.20, 1.20, 1.20)),
        Cell(.female, .years36To59, .benchPress, 39_817, Boundary(0.70, 0.70, 0.71), Boundary(1.14, 1.14, 1.14)),
        Cell(.female, .years60To79, .benchPress, 3_925, Boundary(0.56, 0.56, 0.57), Boundary(0.93, 0.93, 0.94)),
        Cell(.female, .years18To35, .deadlift, 113_654, Boundary(1.68, 1.68, 1.68), Boundary(2.45, 2.45, 2.46)),
        Cell(.female, .years36To59, .deadlift, 47_205, Boundary(1.50, 1.49, 1.50), Boundary(2.28, 2.28, 2.29)),
        Cell(.female, .years60To79, .deadlift, 5_158, Boundary(1.27, 1.26, 1.28), Boundary(1.98, 1.97, 2.00)),
        Cell(.male, .years18To35, .squat, 103_984, Boundary(1.93, 1.93, 1.93), Boundary(2.63, 2.63, 2.63)),
        Cell(.male, .years36To59, .squat, 39_817, Boundary(1.67, 1.67, 1.68), Boundary(2.38, 2.38, 2.39)),
        Cell(.male, .years60To79, .squat, 3_925, Boundary(1.23, 1.22, 1.24), Boundary(1.98, 1.97, 1.99)),
        Cell(.male, .years18To35, .benchPress, 306_061, Boundary(1.31, 1.31, 1.31), Boundary(1.81, 1.81, 1.81)),
        Cell(.male, .years36To59, .benchPress, 111_152, Boundary(1.26, 1.29, 1.27), Boundary(1.77, 1.77, 1.77)),
        Cell(.male, .years60To79, .benchPress, 22_289, Boundary(1.00, 0.99, 1.00), Boundary(1.47, 1.46, 1.48)),
        Cell(.male, .years18To35, .deadlift, 249_077, Boundary(2.24, 2.23, 2.24), Boundary(3.03, 3.03, 3.03)),
        Cell(.male, .years36To59, .deadlift, 68_074, Boundary(1.95, 1.94, 1.95), Boundary(2.75, 2.74, 2.75)),
        Cell(.male, .years60To79, .deadlift, 13_167, Boundary(1.61, 1.60, 1.62), Boundary(2.44, 2.42, 2.44)),
    ]

    public static func assess(_ result: MeetResult) -> Assessment {
        let stratum = resolveStratum(result)
        guard let stratum = stratum.value else {
            return .unavailable(stratum.reason ?? .sourceCellMissing)
        }
        let ratio = resolveRatio(result)
        guard let ratio = ratio.value else { return .unavailable(ratio.reason ?? .ratioInvalid) }
        guard let cell = cells.first(where: {
            $0.category == stratum.category && $0.ageBand == stratum.ageBand && $0.lift == stratum.lift
        }) else { return .unavailable(.sourceCellMissing) }
        guard valid(cell) else { return .unavailable(.sourceBoundsInvalid) }

        let nearBoundary = cell.p20.confidenceLower...cell.p20.confidenceUpper ~= ratio
            || cell.p80.confidenceLower...cell.p80.confidenceUpper ~= ratio
        let position: Position = if nearBoundary {
            .nearBoundary
        } else if ratio < cell.p20.value {
            .belowRange
        } else if ratio > cell.p80.value {
            .aboveRange
        } else {
            .withinRange
        }
        return .available(Comparison(cell: cell, ratio: ratio, position: position))
    }

    private static func resolveStratum(_ result: MeetResult) -> Resolution<Stratum> {
        guard !result.categoryDeclined else { return .unavailable(.categoryDeclined) }
        guard let category = result.category else { return .unavailable(.categoryNotSelected) }
        guard let age = result.ageAtMeet else { return .unavailable(.ageMissing) }
        guard (18...79).contains(age) else { return .unavailable(.ageUnsupported) }
        guard sourcePeriod.contains(result.meetYear) else { return .unavailable(.meetYearUnsupported) }
        guard let name = ExerciseCatalog.englishName(of: result.exerciseID),
              let lift = Lift.allCases.first(where: { $0.exerciseName == name }) else {
            return .unavailable(.exerciseUnsupported)
        }
        let ageBand: AgeBand = switch age {
        case 18...35: .years18To35
        case 36...59: .years36To59
        default: .years60To79
        }
        return .valid(Stratum(category: category, ageBand: ageBand, lift: lift))
    }

    private static func resolveRatio(_ result: MeetResult) -> Resolution<Double> {
        guard result.reps == 1 else { return .unavailable(.notSingle) }
        guard let load = result.load else { return .unavailable(.loadMissing) }
        let loadKg = result.loadUnit.kilograms(from: load) ?? .nan
        guard loadKg.isFinite, loadKg > 0 else { return .unavailable(.loadInvalid) }
        guard let bodyMass = result.sameMeetBodyMass else { return .unavailable(.bodyMassMissing) }
        let bodyMassKg = result.bodyMassUnit.kilograms(from: bodyMass) ?? .nan
        guard bodyMassKg.isFinite, bodyMassKg > 0 else { return .unavailable(.bodyMassInvalid) }
        guard result.confirmsTestedUnequippedCategory,
              result.confirmsSuccessfulHeaviestJudgedAttempt else { return .unavailable(.meetNotConfirmed) }
        let ratio = loadKg / bodyMassKg
        guard ratio.isFinite, ratio > 0 else { return .unavailable(.ratioInvalid) }
        return .valid(ratio)
    }

    private static func valid(_ cell: Cell) -> Bool {
        let boundaries = [cell.p20, cell.p80]
        guard cell.sampleCount > 0, boundaries.allSatisfy({
            $0.value.isFinite && $0.value > 0 && $0.confidenceLower.isFinite && $0.confidenceUpper.isFinite
                && $0.confidenceLower > 0 && $0.confidenceLower <= $0.value && $0.value <= $0.confidenceUpper
        }) else { return false }
        return cell.p20.value < cell.p80.value && cell.p20.confidenceUpper < cell.p80.confidenceLower
    }
}
