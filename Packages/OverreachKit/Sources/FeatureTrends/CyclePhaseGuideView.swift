import DesignSystem
import Domain
import SwiftUI
import TrendsPresentation

/// The This phase screen: general text about the picked phase, then what is known per outcome.
struct CyclePhaseGuideView: View {
    @State private var model: CyclePhaseGuideModel

    init(model: CyclePhaseGuideModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                Text("General information from studies of groups, not from your data.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                phaseCard
                Text("Across the cycle").font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(model.outcomes) { outcome in
                    Card {
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            Text(outcome.name).font(.subheadline.weight(.semibold))
                            Text(outcome.entry.text).font(.subheadline)
                            EvidencePill(outcome.entry.evidence)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
                Card {
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text("Eating").font(.subheadline.weight(.semibold))
                        Text(model.fuelling.text).font(.subheadline)
                        EvidencePill(model.fuelling.evidence)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
                sources
                Text(model.disclaimer).font(.footnote).foregroundStyle(.secondary)
            }
            .padding(Spacing.medium)
        }
        .navigationTitle("This phase")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private var phaseCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Picker("Phase", selection: $model.selection) {
                    if model.selection == nil {
                        Text("Choose a phase").tag(CyclePhase?.none)
                    }
                    ForEach(model.options) { option in
                        Text(option.name).tag(CyclePhase?.some(option.phase))
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("cycle.phase.picker")
                if let note = model.estimateNote {
                    Text(note).font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(model.estimateCaveats, id: \.self) { Text($0).font(.footnote).foregroundStyle(.secondary) }
                if let description = model.description {
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text(description.text)
                        EvidencePill(description.evidence)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var sources: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: Spacing.small) {
                ForEach(model.sources) { source in
                    Link(destination: source.url) {
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            Text(source.topic).font(.footnote.weight(.semibold))
                            Text(verbatim: source.citation).font(.footnote)
                        }
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .accessibilityHint(Text("Opens in the browser"))
                }
            }
        } label: {
            Text("Sources").multilineTextAlignment(.leading)
        }
    }
}

/// The evidence level of one text, in words: shape and text carry it, never a status colour.
private struct EvidencePill: View {
    private let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.caption)
            .padding(.horizontal, Spacing.small)
            .padding(.vertical, Spacing.xSmall)
            .overlay(Capsule().stroke(Color.secondary.opacity(0.5)))
    }
}
