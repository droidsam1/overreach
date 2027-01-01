import DesignSystem
import SwiftUI
import TrendsPresentation

/// Your patterns: three groups of outcomes, each with its estimate, spread and cycle count.
struct CyclePatternsView: View {
    @State private var model: CyclePatternsModel

    init(model: CyclePatternsModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                switch model.state {
                case .loading:
                    LoadingState("Loading…")
                case .trackingOff:
                    ListEmptyState(
                        title: "Cycle tracking is off", systemImage: "calendar",
                        description: Text("Turn it on in Settings, under Training profile.")
                    )
                case .notNaturalCycle(let message), .notEnough(let message):
                    Card { Text(message).font(.subheadline) }
                    footer
                case .failed(let message):
                    InlineNotice(Text(message), tone: .critical, retry: { Task { await model.load() } })
                case .ready(let screen):
                    content(screen)
                    footer
                }
            }
            .padding(Spacing.medium)
        }
        .navigationTitle("Your patterns")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await model.load() }
        .refreshable { await model.load() }
    }

    @ViewBuilder private func content(_ screen: CyclePatternsModel.Screen) -> some View {
        ForEach(screen.groups) { group in
            Text(group.title).font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(group.rows) { row in
                Card {
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text(row.name).font(.subheadline.weight(.semibold))
                        if let estimate = row.estimate { Text(estimate).font(.subheadline) }
                        if let count = row.count { Text(count).font(.footnote).foregroundStyle(.secondary) }
                        if let note = row.exploratory {
                            Text(note).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        if let pending = screen.pending { Text(pending).font(.subheadline) }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            Text(model.comparison)
            Text(model.evidence)
            Text(model.disclaimer)
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}
