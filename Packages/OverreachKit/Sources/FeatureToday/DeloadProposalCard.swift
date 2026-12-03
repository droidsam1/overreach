import DesignSystem
import SwiftUI
import TodayPresentation

struct DeloadProposalCard<SessionPreview: View>: View {
    let model: TodayModel
    let advice: DeloadAdvice
    let explanation: DeloadExplanation
    let recoveryHistory: (() -> AnyView)?
    let primaryTitle: String?
    @ViewBuilder let sessionPreview: () -> SessionPreview

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Label(DeloadProposalText.title(steadier: steadier), systemImage: "arrow.down.right.circle.fill")
                .font(.headline)
                .foregroundStyle(StatusTone.caution.accent)
                .accessibilityAddTraits(.isHeader)
            if primaryTitle == nil { Text(explanation.summary).font(.subheadline) }
            if primaryTitle != nil {
                startButton.buttonStyle(PrimaryButtonStyle())
            } else {
                startButton.buttonStyle(SecondaryButtonStyle())
            }
            Button { Task { await model.postponeDeload() } } label: {
                Text(DeloadProposalText.postpone).frame(minHeight: 44)
            }
            NavigationLink {
                detail
            } label: {
                Text(DeloadProposalText.details).frame(minHeight: 44)
            }
        }
    }

    private var steadier: Bool { explanation.lifeStress == .reported }

    private var startButton: some View {
        Button(primaryTitle ?? DeloadProposalText.start(steadier: steadier)) { Task { await model.acceptDeload() } }
            .controlSize(.large)
    }

    private var detail: some View {
        List {
            Section(DeloadProposalText.whyNow) {
                ForEach(explanation.trainingReasons, id: \.self) { reason in
                    Text(reason)
                }
                if !explanation.recoveryReasons.isEmpty {
                    Text(DeloadProposalText.supportingRecovery).font(.subheadline.weight(.semibold))
                    ForEach(explanation.recoveryReasons, id: \.self) { reason in
                        Text(reason)
                    }
                }
            }
            if !explanation.stressContext.isEmpty {
                Section(DeloadProposalText.yourStress) {
                    ForEach(explanation.stressContext, id: \.self) { Text($0) }
                }
            }
            Section(DeloadProposalText.lastRest) {
                Text(explanation.lastRest)
                if let recoveryHistory {
                    NavigationLink {
                        recoveryHistory()
                    } label: {
                        Text(DeloadProposalText.history)
                    }
                }
            }
            Section(DeloadProposalText.whatChanges) {
                Text(advice.planText)
                DisclosureGroup(DeloadProposalText.session) {
                    sessionPreview()
                }
            }
            Section(DeloadProposalText.evidence) {
                ForEach(explanation.evidence) { line in
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text(line.text)
                        Text(line.level).font(.caption).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                ReadingLinks(items: explanation.readings.map(ReadingLinkItem.init))
            }
        }
        .navigationTitle(DeloadProposalText.details)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
