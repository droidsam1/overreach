import DesignSystem
import Domain
import PresentationKit
import SwiftUI
import TodayPresentation

extension TodayView {
    /// A deload proposal with its reasons and the plan, or the deload week in progress.
    @ViewBuilder func deload(_ advice: DeloadAdvice, primaryTitle: String? = nil) -> some View {
        if let primaryTitle {
            deloadContent(advice, primaryTitle: primaryTitle)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Card(radius: Radius.tile) { deloadContent(advice, primaryTitle: nil) }
        }
    }

    private func deloadContent(_ advice: DeloadAdvice, primaryTitle: String?) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            switch advice.state {
            case let .proposed(explanation):
                DeloadProposalCard(
                    model: model, advice: advice, explanation: explanation,
                    recoveryHistory: recoveryHistory, primaryTitle: primaryTitle
                ) {
                    deloadApplication
                }
            case let .inProgress(lastDay, forLifeStress):
                Label(
                    DeloadProposalText.weekInProgress(steadier: forLifeStress),
                    systemImage: "arrow.down.right.circle.fill"
                )
                    .font(.headline)
                    .foregroundStyle(.tint)
                Text(advice.planText).font(.subheadline)
                Text("Until \(lastDay.formatted(.dateTime.weekday(.wide).day().month()))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                deloadApplication
            case let .confirmBreak(period):
                Label("Did you already take a break?", systemImage: "questionmark.circle.fill")
                    .font(.headline)
                    .foregroundStyle(StatusTone.caution.accent)
                Text(period.details.dates).font(.subheadline)
                if let strength = period.details.strength { Text(strength).font(.subheadline) }
                if let running = period.details.running { Text(running).font(.subheadline) }
                Text(period.details.reason)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                ViewThatFits(in: .horizontal) {
                    HStack { breakAnswers }
                    VStack(alignment: .leading, spacing: Spacing.small) { breakAnswers }
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    /// How to apply the deload: the next session with fewer sets and less load, or a general example.
    @ViewBuilder private var deloadApplication: some View {
        if let howTo = model.deloadHowTo {
            Text(howTo).font(.subheadline)
        }
        if let session = model.deloadSession {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text(session.heading).font(.subheadline.weight(.semibold))
                ForEach(session.rows) { row in
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text(row.title).font(.subheadline.weight(.medium))
                        Text(row.reference).foregroundStyle(.secondary)
                        Text(row.deload)
                    }
                    .font(.subheadline)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        nextSessionPicker
    }

    /// Lets the athlete say which workout comes next when there is no plan.
    @ViewBuilder var nextSessionPicker: some View {
        if !model.strengthChoices.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                if let note = model.strengthChoiceNote {
                    Text(note).font(.footnote).foregroundStyle(.secondary)
                }
                Menu {
                    ForEach(model.strengthChoices) { choice in
                        Button {
                            model.chooseStrengthSession(choice.id)
                        } label: {
                            if choice.isSelected {
                                Label(choice.title, systemImage: "checkmark")
                            } else {
                                Text(choice.title)
                            }
                        }
                    }
                } label: {
                    Label("Choose your next session", systemImage: "list.bullet")
                        .font(.subheadline)
                }
            }
        }
    }
}
