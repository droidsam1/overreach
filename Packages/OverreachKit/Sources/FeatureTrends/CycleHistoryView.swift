import Charts
import DesignSystem
import Domain
import SwiftUI
import TrendsPresentation

/// Cycle history. Previous cycles open in the calendar, where a day can be corrected.
struct CycleHistoryView: View {
    @State private var model: CycleHistoryModel
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption2) private var barRowHeight = 24.0
    private let calendarModel: @MainActor (CalendarDay?) -> CycleCalendarModel

    init(model: CycleHistoryModel, calendarModel: @escaping @MainActor (CalendarDay?) -> CycleCalendarModel) {
        _model = State(initialValue: model)
        self.calendarModel = calendarModel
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
                    InlineNotice(Text(message), tone: .critical, retry: { Task { await model.load() } })
                case .ready(let statistics):
                    content(statistics)
                }
            }
            .padding(Spacing.medium)
        }
        .navigationTitle("Cycle history")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await model.load() }
        .refreshable { await model.load() }
    }

    @ViewBuilder private func content(_ statistics: CycleHistoryModel.Statistics) -> some View {
        if let notice = statistics.notice { Text(notice).font(.subheadline) }
        if let regularity = statistics.regularity {
            Card {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text(regularity).font(.headline)
                    ForEach(statistics.regularityReasons, id: \.self) { Text($0).font(.subheadline) }
                    if let evidence = statistics.regularityEvidence {
                        Text(evidence).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
        }
        if statistics.isEmpty {
            Text(statistics.emptyText).font(.subheadline)
        }
        if !statistics.cycles.isEmpty {
            lengths(statistics)
        }
        if !statistics.symptoms.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text("Days with each symptom").font(.headline).accessibilityAddTraits(.isHeader)
                    ForEach(statistics.symptoms, id: \.name) { symptom in
                        LabeledContent(symptom.name, value: symptom.days.formatted())
                            .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        if !statistics.cycles.isEmpty {
            previousCycles(statistics.cycles)
            DisclosureGroup {
                Text(
                    """
                    A cycle runs from the first day of one period to the day before the next. \
                    Cycles marked as left out do not count towards the medians or regularity.
                    """
                )
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            } label: {
                // Disclosure and link labels centre their wrapped lines unless told otherwise.
                Text("How this is worked out").multilineTextAlignment(.leading)
            }
        }
        Text(model.disclaimer).font(.footnote).foregroundStyle(.secondary)
    }

    private func lengths(_ statistics: CycleHistoryModel.Statistics) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Cycle length in days").font(.headline).accessibilityAddTraits(.isHeader)
                lengthChart(statistics)
                Text("Oldest at the top. * Left out.").font(.footnote).foregroundStyle(.secondary)
                ForEach(
                    [statistics.medianCycleLength, statistics.medianBleedingLength, statistics.rangeHits]
                        .compactMap { $0 },
                    id: \.self
                ) { Text($0).font(.subheadline) }
            }
        }
    }

    /// One row per cycle, so every start date stays readable with twelve bars and large text.
    private func lengthChart(_ statistics: CycleHistoryModel.Statistics) -> some View {
        let bars = statistics.bars
        let labels = Dictionary(uniqueKeysWithValues: bars.map { ($0.id.description, $0.axisLabel) })
        // Room after the longest bar for its number.
        let room = typeSize.isAccessibilitySize ? 1.5 : 1.15
        return Chart(bars) { cycle in
            BarMark(x: .value("Days", cycle.days), y: .value("Start", cycle.id.description))
                .foregroundStyle(cycle.exclusion == nil ? Color.accentColor : Color.secondary.opacity(0.4))
                .annotation(position: .trailing) {
                    Text(cycle.exclusion == nil ? "\(cycle.days)" : "\(cycle.days)*").font(.caption2)
                }
        }
        .chartXScale(domain: 0...Double(statistics.longestBar) * room)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisValueLabel {
                    if let id = value.as(String.self), let label = labels[id] {
                        Text(label).font(.caption2)
                    }
                }
            }
        }
        .frame(height: Double(bars.count) * barRowHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(statistics.chartSummary ?? "")
    }

    private func previousCycles(_ cycles: [CycleHistoryModel.Cycle]) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: Spacing.small) {
                ForEach(cycles.reversed()) { cycle in
                    NavigationLink {
                        CycleCalendarView(model: calendarModel(cycle.id))
                    } label: {
                        HStack(spacing: Spacing.small) {
                            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                                Text(cycle.start).font(.subheadline.weight(.semibold))
                                Text(cycle.detail).font(.subheadline)
                                if let exclusion = cycle.exclusion {
                                    Text(exclusion).font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.right").foregroundStyle(.tertiary).accessibilityHidden(true)
                        }
                        .multilineTextAlignment(.leading)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .accessibilityElement(children: .combine)
                    Divider()
                }
            }
        } label: {
            Text("Previous cycles").multilineTextAlignment(.leading)
        }
    }
}
