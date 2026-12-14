import Analytics
import Domain
import Testing

struct PowerliftingReferenceTests {
    @Test func sourceTableContainsOnlyTheSpecifiedAgeCategoryLiftCellsAndCounts() {
        #expect(PowerliftingReference.cells.count == 18)
        let rows = PowerliftingReference.cells.map { cell in
            "\(cell.category.rawValue)|\(cell.ageBand.rawValue)|\(cell.lift.rawValue)|\(cell.sampleCount)|"
                + "\(cell.p20.value)|\(cell.p20.confidenceLower)|\(cell.p20.confidenceUpper)|"
                + "\(cell.p80.value)|\(cell.p80.confidenceLower)|\(cell.p80.confidenceUpper)"
        }
        #expect(rows == [
            "female|years18To35|squat|127378|1.4|1.39|1.4|2.07|2.06|2.07",
            "female|years36To59|squat|56986|1.17|1.17|1.18|1.85|1.85|1.86",
            "female|years60To79|squat|6191|0.87|0.85|0.89|1.48|1.47|1.5",
            "female|years18To35|benchPress|103984|0.77|0.76|0.77|1.2|1.2|1.2",
            "female|years36To59|benchPress|39817|0.7|0.7|0.71|1.14|1.14|1.14",
            "female|years60To79|benchPress|3925|0.56|0.56|0.57|0.93|0.93|0.94",
            "female|years18To35|deadlift|113654|1.68|1.68|1.68|2.45|2.45|2.46",
            "female|years36To59|deadlift|47205|1.5|1.49|1.5|2.28|2.28|2.29",
            "female|years60To79|deadlift|5158|1.27|1.26|1.28|1.98|1.97|2.0",
            "male|years18To35|squat|103984|1.93|1.93|1.93|2.63|2.63|2.63",
            "male|years36To59|squat|39817|1.67|1.67|1.68|2.38|2.38|2.39",
            "male|years60To79|squat|3925|1.23|1.22|1.24|1.98|1.97|1.99",
            "male|years18To35|benchPress|306061|1.31|1.31|1.31|1.81|1.81|1.81",
            "male|years36To59|benchPress|111152|1.26|1.29|1.27|1.77|1.77|1.77",
            "male|years60To79|benchPress|22289|1.0|0.99|1.0|1.47|1.46|1.48",
            "male|years18To35|deadlift|249077|2.24|2.23|2.24|3.03|3.03|3.03",
            "male|years36To59|deadlift|68074|1.95|1.94|1.95|2.75|2.74|2.75",
            "male|years60To79|deadlift|13167|1.61|1.6|1.62|2.44|2.42|2.44",
        ])
        #expect(PowerliftingReference.cells.first {
            $0.category == .female && $0.ageBand == .years18To35 && $0.lift == .squat
        }?.sampleCount == 127_378)
        #expect(PowerliftingReference.cells.first {
            $0.category == .male && $0.ageBand == .years60To79 && $0.lift == .deadlift
        }?.sampleCount == 13_167)
        #expect(PowerliftingReference.sourcePeriod == 1968...2022)
        #expect(PowerliftingReference.licenseTitle.contains("CC BY 4.0"))
    }

    @Test func exactAgeBoundariesSelectPublishedStrataWithoutInterpolation() throws {
        let squat = try namedExercise("Squat (Barbell)")
        for (age, band, expectedCount) in [
            (18, PowerliftingReference.AgeBand.years18To35, 127_378),
            (35, .years18To35, 127_378),
            (36, .years36To59, 56_986),
            (59, .years36To59, 56_986),
            (60, .years60To79, 6_191),
            (79, .years60To79, 6_191),
        ] {
            let comparison = try #require(available(assess(result(exercise: squat, age: age))))
            #expect(comparison.cell.ageBand == band)
            #expect(comparison.cell.sampleCount == expectedCount)
        }
    }

    @Test func publishedConfidenceIntervalEdgesAreInclusiveAndNeutral() throws {
        let squat = try namedExercise("Squat (Barbell)")
        let lowCI = try #require(available(assess(result(exercise: squat, age: 30, load: 139, bodyMass: 100))))
        let highCI = try #require(available(assess(result(exercise: squat, age: 30, load: 206, bodyMass: 100))))
        #expect(lowCI.position == .nearBoundary)
        #expect(highCI.position == .nearBoundary)

        let inside = try #require(available(assess(result(exercise: squat, age: 30, load: 180, bodyMass: 100))))
        let below = try #require(available(assess(result(exercise: squat, age: 30, load: 100, bodyMass: 100))))
        let above = try #require(available(assess(result(exercise: squat, age: 30, load: 300, bodyMass: 100))))
        #expect(inside.position == .withinRange)
        #expect(below.position == .belowRange)
        #expect(above.position == .aboveRange)
    }

    @Test func ageAndMeetOutsidePublishedCoverageAreUnavailable() throws {
        let squat = try namedExercise("Squat (Barbell)")
        #expect(assess(result(exercise: squat, age: 17)) == .unavailable(.ageUnsupported))
        #expect(assess(result(exercise: squat, age: 80)) == .unavailable(.ageUnsupported))
        #expect(assess(result(exercise: squat, age: nil)) == .unavailable(.ageMissing))
        #expect(assess(result(exercise: squat, meetYear: 2023)) == .unavailable(.meetYearUnsupported))
        #expect(assess(result(exercise: squat, meetYear: 1967)) == .unavailable(.meetYearUnsupported))
    }

    @Test func skippedAndMissingCategoriesAreDistinctAndNeverInferred() throws {
        let squat = try namedExercise("Squat (Barbell)")
        #expect(assess(result(exercise: squat, category: nil)) == .unavailable(.categoryNotSelected))
        #expect(assess(result(exercise: squat, category: nil, declined: true)) == .unavailable(.categoryDeclined))
    }

    @Test func unsupportedBodyMassAndLiftValuesDoNotProduceARatio() throws {
        let squat = try namedExercise("Squat (Barbell)")
        #expect(assess(result(exercise: squat, bodyMass: nil)) == .unavailable(.bodyMassMissing))
        #expect(assess(result(exercise: squat, bodyMass: 0)) == .unavailable(.bodyMassInvalid))
        #expect(assess(result(exercise: squat, bodyMass: -.infinity)) == .unavailable(.bodyMassInvalid))
        #expect(assess(result(exercise: squat, load: 0)) == .unavailable(.loadInvalid))
        #expect(assess(result(
            exercise: squat, load: .greatestFiniteMagnitude, bodyMass: .leastNonzeroMagnitude
        )) == .unavailable(.ratioInvalid))
        #expect(assess(result(exercise: squat, reps: 2)) == .unavailable(.notSingle))
    }

    @Test func unitConversionProducesTheSameRatioAndRejectsAnUnconfirmedMeet() throws {
        let bench = try namedExercise("Bench Press (Barbell)")
        let kilograms = result(exercise: bench, load: 95, bodyMass: 100)
        let pounds = result(
            exercise: bench, load: 95 / WeightUnit.pounds.kilogramsPerUnit, loadUnit: .pounds,
            bodyMass: 100 / WeightUnit.pounds.kilogramsPerUnit, bodyMassUnit: .pounds
        )

        let kgRatio = try #require(available(assess(kilograms))).ratio
        let poundRatio = try #require(available(assess(pounds))).ratio
        #expect(abs(kgRatio - poundRatio) < 0.000_001)

        let unconfirmed = result(exercise: bench, confirms: false)
        #expect(assess(unconfirmed) == .unavailable(.meetNotConfirmed))
    }

    @Test func arbitraryExerciseVariantsDoNotMapToCompetitionLifts() throws {
        let boxSquat = try namedExercise("Box Squat (Barbell)")
        #expect(assess(result(exercise: boxSquat)) == .unavailable(.exerciseUnsupported))
        #expect(assess(result(exercise: Exercise(name: "Squat", primaryMuscles: [.quadriceps])))
            == .unavailable(.exerciseUnsupported))
    }

    @Test func invalidPublishedIntervalIsPreservedButSuppressed() throws {
        let bench = try namedExercise("Bench Press (Barbell)")
        let result = result(exercise: bench, age: 40, category: .male)
        let cell = PowerliftingReference.cells.first {
            $0.category == .male && $0.ageBand == .years36To59 && $0.lift == .benchPress
        }
        #expect(cell?.p20.confidenceLower == 1.29)
        #expect(cell?.p20.confidenceUpper == 1.27)
        #expect(assess(result) == .unavailable(.sourceBoundsInvalid))
    }

    private func result(
        exercise: Exercise, reps: Int = 1, age: Int? = 30, category: PowerliftingReference.Category? = .female,
        declined: Bool = false, meetYear: Int = 2020, confirms: Bool = true,
        load: Double? = 180, loadUnit: WeightUnit = .kilograms,
        bodyMass: Double? = 100, bodyMassUnit: WeightUnit = .kilograms
    ) -> PowerliftingReference.MeetResult {
        PowerliftingReference.MeetResult(
            exerciseID: exercise.id, reps: reps, load: load, loadUnit: loadUnit,
            sameMeetBodyMass: bodyMass, bodyMassUnit: bodyMassUnit, ageAtMeet: age, category: category,
            categoryDeclined: declined, meetYear: meetYear,
            confirmsTestedUnequippedCategory: confirms,
            confirmsSuccessfulHeaviestJudgedAttempt: confirms
        )
    }

    private func namedExercise(_ englishName: String) throws -> Exercise {
        try #require(ExerciseCatalog.builtIn.first { ExerciseCatalog.englishName(of: $0.id) == englishName })
    }

    private func assess(_ result: PowerliftingReference.MeetResult) -> PowerliftingReference.Assessment {
        PowerliftingReference.assess(result)
    }

    private func available(
        _ assessment: PowerliftingReference.Assessment
    ) -> PowerliftingReference.Comparison? {
        guard case let .available(comparison) = assessment else { return nil }
        return comparison
    }
}
