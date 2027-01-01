import DesignSystem
import Domain
import SwiftUI
import WorkoutPresentation

struct SetRow: View {
    let number: Int
    @Binding var set: DraftSet
    let showsRepsInReserve: Bool
    let weightUnit: WeightUnit
    let usesDuration: Bool
    let usesDistance: Bool
    let dropHelp: DropSetHelp?
    let onDropChange: (Bool) -> Void
    let onEffortChange: (Double?) -> Void
    let onDoneChange: (Bool) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var completionIdentifier: String {
        let prefix = set.isWarmUp ? "workout.set.done.warmup" : "workout.set.done.working"
        return prefix + "." + String(number)
    }

    var body: some View {
        SetEntryRow(number: SetNumberLabel(number, isWarmUp: set.isWarmUp)) {
            VStack(alignment: .leading) {
                SetValueFields(
                    weight: Binding(
                        get: { weightUnit.value(fromKilograms: set.weightKg) },
                        set: { set.editWeight(weightUnit.kilograms(from: $0)) }
                    ),
                    reps: Binding(get: { set.reps }, set: { set.editReps($0) }),
                    rpe: Binding(get: { set.rpe }, set: onEffortChange),
                    showsRepsInReserve: showsRepsInReserve && !usesDuration,
                    weightUnit: weightUnit == .pounds ? "lb" : "kg",
                    weightAccessibilityLabel: weightUnit == .pounds ? "Weight in pounds" : "Weight in kilograms",
                    duration: usesDuration ? $set.durationSeconds : nil,
                    distance: usesDistance ? $set.distanceMeters : nil,
                    showsWeight: !usesDuration || usesDistance
                )
                if !set.isWarmUp, !usesDuration, !usesDistance, let dropHelp {
                    Menu {
                        if dropHelp.canMark || set.isDropSet == true {
                            if set.isDropSet == true {
                                Button("Use straight set") { onDropChange(false) }
                            } else {
                                Button("Mark as drop set") { onDropChange(true) }
                            }
                        }
                        Text(dropHelp.detail)
                    } label: {
                        if set.isDropSet == true {
                            Label("Drop set", systemImage: "info.circle")
                        } else {
                            Label("Set technique", systemImage: "info.circle")
                        }
                    }
                }
            }
        } action: {
            Toggle(isOn: Binding(get: { set.isDone }, set: onDoneChange)) {
                Label("Set \(number) done", systemImage: set.isDone ? "checkmark.circle.fill" : "circle")
                    .labelStyle(.iconOnly)
                    .font(.title3)
                    // A short checkmark transition; Reduce Motion keeps the haptic and drops the animation.
                    .contentTransition(.symbolEffect(.replace))
                    .animation(reduceMotion ? nil : .snappy, value: set.isDone)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .toggleStyle(.button)
            .accessibilityIdentifier(completionIdentifier)
            // Confirms completion without looking at the screen.
            .haptic(.completed, trigger: set.isDone) { _, isDone in isDone }
        }
    }
}
