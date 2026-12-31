import DesignSystem
import PresentationKit
import SwiftUI
import WorkoutPresentation

/// Optional help that leaves the live logger and its rest timer in place.
struct WorkoutTechniqueButton: View {
    let technique: ExerciseTechnique
    let exerciseName: String
    let rest: RestTimerModel
    @State private var isShowingTechnique = false
    @AccessibilityFocusState private var isButtonFocused: Bool

    private func restoreFocus() { isButtonFocused = true }

    var body: some View {
        Button {
            isShowingTechnique = true
        } label: {
            Label(technique.title, systemImage: "lightbulb")
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityValue(Text(exerciseName))
        .accessibilityFocused($isButtonFocused)
        .accessibilityIdentifier(ExerciseTechnique.workoutAccessibilityID(exerciseName))
        .sheet(isPresented: $isShowingTechnique, onDismiss: restoreFocus) {
            NavigationStack {
                List {
                    Section {
                        ForEach(Array(technique.cues.enumerated()), id: \.offset) { index, cue in
                            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                                Text(cue.title).font(.headline)
                                Text(cue.text).font(.body)
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier(ExerciseTechnique.cueAccessibilityID(index))
                        }
                    }
                    Section {
                        Text(technique.stoppingExplanation)
                        Text(technique.safety)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Text(HealthAdviceText.disclaimer)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .navigationTitle(technique.title)
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { isShowingTechnique = false }
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    if rest.isActive { RestTimerView(model: rest) }
                }
            }
        }
    }
}
