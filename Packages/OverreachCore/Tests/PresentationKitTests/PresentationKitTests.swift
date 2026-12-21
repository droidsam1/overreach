import Domain
import Foundation
import PresentationKit
import Testing

@Suite("PresentationKit")
struct PresentationKitTests {
    @Test func searchIgnoresCaseAccentsAndSpacing() {
        #expect(SearchText.matches("JALÓN  al", ["Lat Pulldown", "jalon al pecho"]))
        #expect(!SearchText.matches("remo", ["Lat Pulldown", "jalon al pecho"]))
        #expect(SearchText.matches("", ["anything"]))
    }

    @Test func muscleListFollowsCatalogOrder() {
        #expect(MuscleGroup.displayList([.triceps, .chest, .shoulders]) == "Chest, Shoulders, Triceps")
        #expect(MuscleGroup.displayList([]) == "")
    }

    @Test func everyValueHasADisplayName() {
        #expect(MuscleGroup.allCases.allSatisfy { !$0.displayName.isEmpty })
        #expect(Equipment.allCases.allSatisfy { !$0.displayName.isEmpty })
    }

    @Test func cardioKindsMapToRecordedSportsAndSummaryText() {
        let cases: [CardioActivity.Kind: (RecordedSport, String)] = [
            .cycling: (.cycling, "Cycling"),
            .indoorCycling: (.cycling, "Indoor cycling"),
            .swimming: (.swimming, "Swimming")
        ]
        for (kind, (marker, label)) in cases {
            let activity = CardioActivity(
                id: kind.rawValue, source: .garmin, kind: kind,
                startedAt: Date(timeIntervalSince1970: 0), durationSeconds: 60
            )
            let summary = CardioActivitySummary(activity, format: .init())
            #expect(kind.recordedSport == marker)
            #expect(summary.sport == label)
        }
    }

    @Test func recordedSportMarkerLabels() {
        let labels: [RecordedSport: String] = [
            .strength: "Strength", .running: "Running", .cycling: "Cycling", .swimming: "Swimming"
        ]
        for sport in RecordedSport.allCases {
            #expect(sport.displayName == labels[sport])
        }
    }

    @Test func recordedDayPresentationKeepsUniqueOrderedMarkersAndEveryActivity() {
        let date = Date(timeIntervalSince1970: 0)
        let firstRide = CardioActivity(id: "ride-1", source: .garmin, kind: .indoorCycling,
                                       startedAt: date, durationSeconds: 600)
        let secondRide = CardioActivity(id: "ride-2", source: .garmin, kind: .cycling,
                                        startedAt: date.addingTimeInterval(1), durationSeconds: 900)
        let swim = CardioActivity(id: "swim", source: .appleHealth, kind: .swimming,
                                  startedAt: date.addingTimeInterval(2), durationSeconds: 1_200)
        let format = Format()
        let empty = RecordedDayPresentation(sports: [])
        #expect(empty.sports.isEmpty)
        #expect(empty.cardioActivities.isEmpty)
        #expect(!empty.accessibilityLabel.isEmpty)

        let repeated = RecordedDayPresentation(
            sports: [.cycling, .cycling],
            cardioActivities: [
                CardioActivitySummary(firstRide, format: format), CardioActivitySummary(secondRide, format: format),
            ]
        )
        #expect(repeated.sports == [.cycling])
        #expect(repeated.cardioActivities.map(\.id.activityID) == ["ride-1", "ride-2"])
        #expect(repeated.cardioActivities.map(\.sport) == ["Indoor cycling", "Cycling"])

        let mixed = RecordedDayPresentation(
            sports: [.swimming, .strength, .cycling, .running, .cycling],
            cardioActivities: [
                CardioActivitySummary(firstRide, format: format), CardioActivitySummary(swim, format: format),
            ]
        )
        #expect(mixed.sports == [.strength, .running, .cycling, .swimming])
        #expect(mixed.accessibilityLabel.contains("Strength"))
        #expect(mixed.accessibilityLabel.contains("Running"))
        #expect(mixed.accessibilityLabel.contains("Cycling"))
        #expect(mixed.accessibilityLabel.contains("Swimming"))
    }

    // MARK: Exercise names (ADR-0031)

    private func builtIn(_ name: String) -> Exercise {
        // An unknown name gives an exercise outside the catalog, so the expectations below fail.
        ExerciseCatalog.builtIn.first { $0.name == name } ?? Exercise(name: name, primaryMuscles: [])
    }

    @Test func builtInExercisesShowTheirSpanishNameInSpanishAndGalician() {
        let squat = builtIn("Squat (Barbell)")
        #expect(squat.displayName(language: "es") == "Sentadilla (barra)")
        #expect(squat.displayName(language: "gl") == "Sentadilla (barra)")
        #expect(squat.displayName(language: "en") == "Squat (Barbell)")
    }

    @Test func customAndChangedExercisesKeepTheirOwnName() {
        let custom = Exercise(name: "Press Landmine", primaryMuscles: [.shoulders], isCustom: true)
        #expect(custom.displayName(language: "es") == "Press Landmine")
        var renamed = builtIn("Squat (Barbell)")
        renamed.name = "Mi sentadilla"
        #expect(renamed.displayName(language: "es") == "Mi sentadilla")
    }

    @Test func listsSortByTheDisplayedName() {
        let exercises = [builtIn("Bench Press (Barbell)"), builtIn("Deadlift (Barbell)"), builtIn("Pull Up")]
        #expect(Exercise.byDisplayName(exercises, language: "en").map(\.name)
            == ["Bench Press (Barbell)", "Deadlift (Barbell)", "Pull Up"])
        // Dominadas, Peso muerto, Press de banca
        #expect(Exercise.byDisplayName(exercises, language: "es").map(\.name)
            == ["Pull Up", "Deadlift (Barbell)", "Bench Press (Barbell)"])
    }

    @Test func searchFindsExercisesInEnglishAndSpanish() {
        let catalog = ExerciseCatalog.builtIn
        let names = { (query: String) in SearchText.filter(catalog, by: query).map(\.name) }
        #expect(names("press de banca").contains("Bench Press (Barbell)"))
        #expect(names("bench press").contains("Bench Press (Barbell)"))
        #expect(names("jalón al pecho") == ["Lat Pulldown (Cable)", "Lat Pulldown (Machine)"])
        #expect(names("lat pulldown") == ["Lat Pulldown (Cable)", "Lat Pulldown (Machine)"])
        #expect(names("zancada con barra") == ["Lunge (Barbell)"])
        #expect(names("elevacion de talones").contains("Seated Calf Raise (Plate Loaded)"))
        let choice = ExerciseChoice(builtIn("Leg Press"))
        #expect(SearchText.matches("prensa de piernas", choice.searchTerms))
        #expect(SearchText.matches("leg press", choice.searchTerms))
    }
}
