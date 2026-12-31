import Domain

public struct ExerciseTechnique: Equatable, Sendable {
    public struct Cue: Equatable, Sendable {
        public let title: String
        public let text: String
    }
    public static func catalogAccessibilityID(_ name: String) -> String { "exercise.catalog." + name }
    public static func workoutAccessibilityID(_ name: String) -> String { "workout.technique.open." + name }
    public static func cueAccessibilityID(_ index: Int) -> String { "exercise.technique.cue." + String(index) }

    public static let evidence = EvidenceReference(key: "exercise-technique-cues", level: .heuristic)
    public let cues: [Cue]
    public var title: String { L10n.text("Technique cues") }
    public var stoppingExplanation: String {
        L10n.text(
            "Technical failure means form or control breaks down. Repetition failure means "
                + "you cannot complete another rep. Stop when technique breaks down."
        )
    }
    public var safety: String { L10n.text("Cues are general guidance. Stop if you feel pain.") }

    public static func forExercise(_ exercise: Exercise) -> Self? {
        guard ExerciseCatalog.reviewedMovement(for: exercise) != nil, let cues = reviewed[exercise.name] else {
            return nil
        }
        return Self(cues: cues)
    }

    private static let reviewed: [String: [Cue]] = [
        "Squat (Barbell)": [
            Cue(
                title: L10n.text("Setup"),
                text: L10n.text("Secure the bar and plant your feet.")
            ),
            Cue(
                title: L10n.text("Range"),
                text: L10n.text("Repeat a comfortable depth.")
            ),
            Cue(
                title: L10n.text("Lowering"),
                text: L10n.text("Lower smoothly without dropping.")
            ),
            Cue(
                title: L10n.text("Stability"),
                text: L10n.text("Brace your trunk before each rep.")
            ),
            Cue(
                title: L10n.text("Common error"),
                text: L10n.text("Avoid letting your heels lift.")
            ),
            Cue(
                title: L10n.text("Technical stop"),
                text: L10n.text("Stop if you lose balance or control.")
            ),
            Cue(
                title: L10n.text("Lengthened work"),
                text: L10n.text("Greater comfortable depth can lengthen the hip and knee extensors.")
            ),
        ],
        "Romanian Deadlift (Barbell)": [
            Cue(
                title: L10n.text("Setup"),
                text: L10n.text("Stand with the bar close to your thighs.")
            ),
            Cue(
                title: L10n.text("Range"),
                text: L10n.text("Hinge at the hips to a repeatable depth.")
            ),
            Cue(
                title: L10n.text("Lowering"),
                text: L10n.text("Lower the bar slowly along your legs.")
            ),
            Cue(
                title: L10n.text("Stability"),
                text: L10n.text("Brace and keep the bar close.")
            ),
            Cue(
                title: L10n.text("Common error"),
                text: L10n.text("Avoid reaching lower by rounding your back.")
            ),
            Cue(
                title: L10n.text("Technical stop"),
                text: L10n.text("Stop when you cannot maintain the hinge.")
            ),
            Cue(
                title: L10n.text("Lengthened work"),
                text: L10n.text("The hinge can lengthen the hamstrings; depth varies.")
            ),
        ],
        "Bench Press (Barbell)": [
            Cue(
                title: L10n.text("Setup"),
                text: L10n.text("Set your feet and grip the bar evenly.")
            ),
            Cue(
                title: L10n.text("Range"),
                text: L10n.text("Lower toward a consistent chest touch if comfortable.")
            ),
            Cue(
                title: L10n.text("Lowering"),
                text: L10n.text("Lower under control without bouncing.")
            ),
            Cue(
                title: L10n.text("Stability"),
                text: L10n.text("Keep your upper back supported on the bench.")
            ),
            Cue(
                title: L10n.text("Common error"),
                text: L10n.text("Avoid letting the wrists fold back.")
            ),
            Cue(
                title: L10n.text("Technical stop"),
                text: L10n.text("Stop if the bar path becomes uncontrolled; use safeties or a spotter.")
            ),
            Cue(
                title: L10n.text("Lengthened work"),
                text: L10n.text("The chest can lengthen near the bottom; use a comfortable range.")
            ),
        ],
        "Seated Row (Cable)": [
            Cue(
                title: L10n.text("Setup"),
                text: L10n.text("Sit with feet braced and take the handle.")
            ),
            Cue(
                title: L10n.text("Range"),
                text: L10n.text("Reach forward and pull toward the torso consistently.")
            ),
            Cue(
                title: L10n.text("Lowering"),
                text: L10n.text("Let the handle return slowly.")
            ),
            Cue(
                title: L10n.text("Stability"),
                text: L10n.text("Keep your feet braced and torso steady.")
            ),
            Cue(
                title: L10n.text("Common error"),
                text: L10n.text("Avoid swinging your torso to pull.")
            ),
            Cue(
                title: L10n.text("Technical stop"),
                text: L10n.text("Stop when you need to swing to finish a rep.")
            ),
            Cue(
                title: L10n.text("Lengthened work"),
                text: L10n.text("Reaching can lengthen the back muscles; cable angle changes the demand.")
            ),
        ],
        "Bicep Curl (Dumbbell)": [
            Cue(
                title: L10n.text("Setup"),
                text: L10n.text("Stand tall with a dumbbell at your side.")
            ),
            Cue(
                title: L10n.text("Range"),
                text: L10n.text("Curl through a comfortable, repeatable elbow arc.")
            ),
            Cue(
                title: L10n.text("Lowering"),
                text: L10n.text("Lower the dumbbell slowly.")
            ),
            Cue(
                title: L10n.text("Stability"),
                text: L10n.text("Keep your upper arm relatively still.")
            ),
            Cue(
                title: L10n.text("Common error"),
                text: L10n.text("Avoid swinging the weight with your torso.")
            ),
            Cue(
                title: L10n.text("Technical stop"),
                text: L10n.text("Stop when you cannot curl without swinging.")
            ),
            Cue(
                title: L10n.text("Lengthened work"),
                text: L10n.text("The biceps lengthen as the elbow opens; demand often peaks near a horizontal forearm.")
            ),
        ],
        "Triceps Pushdown (Cable - Straight Bar)": [
            Cue(
                title: L10n.text("Setup"),
                text: L10n.text("Stand near the cable and grip the straight bar.")
            ),
            Cue(
                title: L10n.text("Range"),
                text: L10n.text("Extend and bend the elbows through a comfortable arc.")
            ),
            Cue(
                title: L10n.text("Lowering"),
                text: L10n.text("Return the bar upward slowly.")
            ),
            Cue(
                title: L10n.text("Stability"),
                text: L10n.text("Keep your upper arms near your sides.")
            ),
            Cue(
                title: L10n.text("Common error"),
                text: L10n.text("Avoid leaning on the bar to force it down.")
            ),
            Cue(
                title: L10n.text("Technical stop"),
                text: L10n.text("Stop when your elbows or torso cannot stay controlled.")
            ),
            Cue(
                title: L10n.text("Lengthened work"),
                text: L10n.text("Bending the elbow lengthens the triceps; cable angle affects demand.")
            ),
        ],
    ]
}
