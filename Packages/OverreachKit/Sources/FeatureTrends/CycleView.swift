import DesignSystem
import SwiftUI
import TrendsPresentation

/// The cycle screen: referral notes, the main card and the log of today.
struct CycleView: View {
    let model: CycleModel

    @State private var log: CycleLogModel?
    @State private var setup: CycleSetupModel?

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
                case .failed(let message):
                    InlineNotice(Text(message), tone: .critical, retry: { reload() })
                case .ready(let screen):
                    content(screen)
                }
            }
            .padding(Spacing.medium)
        }
        .navigationTitle("Cycle")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await model.load() }
        .refreshable { await model.load() }
        .sheet(item: $log) { CycleLogSheet(model: $0, onSaved: reload) }
        .sheet(item: $setup) { CycleSetupView(model: $0, onSaved: reload) }
    }

    @ViewBuilder private func content(_ screen: CycleModel.Screen) -> some View {
        CycleNotes(title: screen.urgentTitle, notes: screen.urgent, tone: .critical)
        if screen.showsFirstUse {
            CycleFirstUseCard { setup = model.setupModel() }
        }
        if screen.mode == .hormonalContraception {
            Button("Set up") { setup = model.setupModel() }
                .buttonStyle(SecondaryButtonStyle())
        }
        CycleMainCard(screen: screen, dayText: model.summary)
        CycleMissedLogCards(model: model, questions: screen.missedLogQuestions)
        logButton(screen)
        CycleNotes(title: screen.discussionTitle, notes: screen.discussion, tone: .caution)
        CyclePracticalNotesCard(notes: screen.practicalNotes)
        if let guide = model.phaseGuideModel() {
            NavigationLink {
                CyclePhaseGuideView(model: guide)
            } label: {
                NavigationCardRow(title: "This phase", symbolName: "text.book.closed")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("cycle.phase")
        }
        NavigationLink {
            CycleCalendarView(model: model.calendarModel())
        } label: {
            NavigationCardRow(title: "Calendar", symbolName: Symbols.history)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("cycle.calendar")
        if let patterns = model.patternsModel() {
            NavigationLink {
                CyclePatternsView(model: patterns)
            } label: {
                NavigationCardRow(title: "Your patterns", symbolName: "arrow.left.arrow.right")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("cycle.patterns")
        }
        NavigationLink {
            CycleHistoryView(model: model.historyModel(), calendarModel: model.calendarModel(month:))
        } label: {
            NavigationCardRow(title: "Cycle history", symbolName: "chart.bar")
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("cycle.history")
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            Text(model.contraceptionWarning)
            Text(model.disclaimer)
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }

    /// One prominent action: during first use it is the set-up button above.
    @ViewBuilder private func logButton(_ screen: CycleModel.Screen) -> some View {
        let isLate = if case .late = screen.nextPeriod { true } else { false }
        let button = Button(isLate ? LocalizedStringKey("Log period") : "Log today") { log = model.todayLogModel() }
        if screen.showsFirstUse {
            button.buttonStyle(SecondaryButtonStyle())
        } else {
            button.buttonStyle(PrimaryButtonStyle())
        }
    }

    private func reload() {
        Task { await model.load() }
    }
}

private struct CycleMainCard: View {
    let screen: CycleModel.Screen
    let dayText: String?

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.small) {
                if let notice = screen.notice { Text(notice).font(.subheadline) }
                if let dayText {
                    Text(dayText).font(.title2.weight(.heavy)).accessibilityAddTraits(.isHeader)
                }
                if let fertile = screen.fertile { CycleFertilityNote(fertile: fertile) }
                if let phase = screen.phase {
                    Text(phase.name).font(.headline)
                    Text(phase.method).font(.footnote).foregroundStyle(.secondary)
                    ForEach(phase.caveats, id: \.self) { Text($0).font(.footnote).foregroundStyle(.secondary) }
                }
                if let note = screen.lutealNote {
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text(note.text).font(.subheadline)
                        Text(note.evidence).font(.footnote).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                nextPeriod
                if let lastBleeding = screen.lastBleeding { Text(lastBleeding).font(.subheadline) }
                if !screen.todaySymptoms.isEmpty {
                    Text("Today's symptoms").font(.subheadline.weight(.semibold))
                    ForEach(screen.todaySymptoms, id: \.self) { Text($0).font(.subheadline) }
                }
            }
        }
    }

    @ViewBuilder private var nextPeriod: some View {
        switch screen.nextPeriod {
        case .range(_, let text, let evidence):
            Text(text).font(.subheadline)
            Text(evidence).font(.footnote).foregroundStyle(.secondary)
        case .late(let title, let advice):
            Text(title).font(.headline)
            Text(advice).font(.subheadline)
        case .unavailable(let reason):
            Text(reason).font(.subheadline)
        case nil:
            EmptyView()
        }
    }
}

/// Referral notes: the heading and a symbol carry their weight, not colour alone.
private struct CycleNotes: View {
    let title: String?
    let notes: [CycleModel.Note]
    let tone: StatusTone

    var body: some View {
        if let title {
            Card(tone: tone) {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    Label(title, systemImage: "exclamationmark.triangle")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(notes, id: \.text) { note in
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            Text(note.text).font(.subheadline)
                            Text(note.evidence).font(.footnote)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }
}
