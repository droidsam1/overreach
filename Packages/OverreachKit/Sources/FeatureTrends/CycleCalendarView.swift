import DesignSystem
import Domain
import SwiftUI
import TrendsPresentation

/// The cycle month calendar. Tapping a day up to today opens its log.
struct CycleCalendarView: View {
    @State private var model: CycleCalendarModel
    @State private var log: CycleLogModel?
    @State private var fitsGrid = true
    @Environment(\.dynamicTypeSize) private var typeSize
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    init(model: CycleCalendarModel) {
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
                case .failed(let message):
                    InlineNotice(Text(message), tone: .critical, retry: { reload() })
                case .ready(let screen):
                    content(screen)
                }
            }
            .padding(Spacing.medium)
        }
        // Seven 44-pt cells plus the margins.
        .onGeometryChange(for: Bool.self) { $0.size.width >= 340 } action: { fitsGrid = $0 }
        .navigationTitle("Calendar")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await model.load() }
        .refreshable { await model.load() }
        .sheet(item: $log) { CycleLogSheet(model: $0, onSaved: reload) }
    }

    @ViewBuilder private func content(_ screen: CycleCalendarModel.Screen) -> some View {
        if let notice = screen.notice { Text(notice).font(.subheadline) }
        header(screen)
        let showsAgenda = typeSize.isAccessibilitySize || !fitsGrid
        if showsAgenda {
            // The warnings come before the list of fertile days, not after a month of rows.
            if let fertile = screen.fertile { CycleFertilityNote(fertile: fertile) }
            agenda(screen)
        } else {
            grid(screen)
        }
        legend(showsFertile: screen.fertile?.days != nil)
        if !showsAgenda, let fertile = screen.fertile { CycleFertilityNote(fertile: fertile) }
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            if let prediction = screen.prediction { Text(prediction).font(.subheadline) }
            if let evidence = screen.predictionEvidence {
                Text(evidence).font(.footnote).foregroundStyle(.secondary)
            }
            Text(model.contraceptionWarning).font(.footnote).foregroundStyle(.secondary)
            Text(model.disclaimer).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func header(_ screen: CycleCalendarModel.Screen) -> some View {
        AdaptiveStack(verticalAlignment: .center, spacing: Spacing.small) {
            Text(screen.title)
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Spacing.small) {
                monthButton("Previous month", systemImage: "chevron.left") { model.showPreviousMonth() }
                monthButton("Next month", systemImage: "chevron.right") { model.showNextMonth() }
                    .disabled(!screen.canShowNextMonth)
            }
        }
    }

    private func monthButton(
        _ title: LocalizedStringKey, systemImage: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
    }

    private func grid(_ screen: CycleCalendarModel.Screen) -> some View {
        LazyVGrid(columns: columns, spacing: 0) {
            ForEach(model.weekdays) { weekday in
                Text(weekday.symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(weekday.name)
            }
            // Negative ids: the weekday headers of this grid already use 0...6.
            ForEach((0..<screen.leadingBlanks).map { -1 - $0 }, id: \.self) { _ in
                Color.clear.frame(height: 1).accessibilityHidden(true)
            }
            ForEach(screen.days) { day in
                if day.isFuture {
                    dayView(day)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(day.accessibilityLabel)
                } else {
                    Button { open(day) } label: { dayView(day) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(day.accessibilityLabel)
                }
            }
        }
        .id(screen.title)
    }

    /// A period or predicted outline wins over the dotted one; the F still marks the day as fertile.
    private func dayView(_ day: CycleCalendarModel.Day) -> some View {
        CalendarDayView(
            number: day.number, ringFraction: nil, showsStrength: false, showsRun: false,
            isToday: day.isToday, isFuture: day.isFuture, isSelected: false,
            outline: day.isPeriod ? .filled : day.isPredicted ? .dashed : day.isFertile ? .dotted : nil,
            showsDash: day.hasEntry, mark: day.isFertile ? "F" : nil
        )
    }

    /// The same days as a list, for large text and narrow screens.
    private func agenda(_ screen: CycleCalendarModel.Screen) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            ForEach(screen.agendaDays) { day in
                if day.isFuture {
                    Text(day.accessibilityLabel)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                } else {
                    Button { open(day) } label: {
                        Text(day.accessibilityLabel)
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Divider()
            }
        }
    }

    private func legend(showsFertile: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.medium) { legendItems(showsFertile: showsFertile) }
            VStack(alignment: .leading, spacing: Spacing.xSmall) { legendItems(showsFertile: showsFertile) }
        }
    }

    @ViewBuilder private func legendItems(showsFertile: Bool) -> some View {
        CalendarLegendItem("Logged period", marker: .dot(.primary))
        CalendarLegendItem("Predicted period range", marker: .dashedCircle(.primary))
        CalendarLegendItem("Other entry logged", marker: .symbol(Symbols.otherEntry))
        if showsFertile {
            CalendarLegendItem("Possibly fertile days (F), from your LH test", marker: .dottedCircle(.primary))
        }
    }

    private func open(_ day: CycleCalendarModel.Day) {
        log = model.logModel(for: day.id)
    }

    private func reload() {
        Task { await model.load() }
    }
}
