import DesignSystem
import Domain
import PresentationKit
import SwiftUI
import TodayPresentation

/// Level 2 of Today: what weighs on the verdict, a card per reason with a signal, the signals in range and rows to the
/// details (`docs/design/today-visual.md`, ADR-0042). It only draws `model.why`; `extra` holds the running advice,
/// deload and movement cards that already live on this screen, drawn in the same style.
struct TodayWhyView<Extra: View>: View {
    let model: TodayModel
    @ViewBuilder let extra: Extra

    var body: some View {
        let why = model.why
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                if let advice = model.symptomAdvice,
                   model.cycleReferralReason != nil || (model.visiblePainGuidance?.title != advice
                       && model.fuellingGuidance?.message != advice) {
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        Label(advice, systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(StatusTone.critical.accent)
                        if let detail = model.symptomUrgencyDetail {
                            Text(verbatim: detail).font(.subheadline)
                        }
                        if let referral = model.cycleReferralReason {
                            Text(verbatim: referral).font(.subheadline)
                        }
                        if let notice = model.symptomAdviceNotice {
                            Text(verbatim: notice).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .whyCard(tone: .critical)
                }
                if let guidance = model.visiblePainGuidance { PainGuidanceView(card: guidance) }
                if model.symptomAdvice == nil, let safety = why.safetyText {
                    Label(safety, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(StatusTone.critical.accent)
                        .whyCard(tone: .critical)
                }
                if let guidance = model.fuellingGuidance {
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        Text(guidance.message).font(.headline)
                        ForEach(guidance.reasons, id: \.self) { Text($0).font(.subheadline) }
                        Text(guidance.evidence).font(.caption)
                        Text(guidance.disclaimer).font(.caption).foregroundStyle(.secondary)
                    }
                    .whyCard()
                }
                if model.showsTrainingGuidance {
                    if let heading = model.whyHeading { narrative(why, heading: heading) }
                    if let maintenance = model.maintenanceContext {
                        Text(maintenance).font(.subheadline).whyCard()
                    }
                    if !why.weights.isEmpty { weighing(why) }
                    ForEach(why.cards) { card in reasonCard(card) }
                    if !why.normal.isEmpty { normalSignals(why) }
                    if !model.rotationExplanation.isEmpty {
                        VStack(alignment: .leading, spacing: Spacing.small) {
                            ForEach(model.rotationExplanation, id: \.self) { Text($0).font(.subheadline) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .whyCard()
                    }
                    extra
                    if !why.rows.isEmpty { rows(why) }
                    NavigationLink("Review rotation suggestions") { TodayRotationFeedbackView(model: model) }
                        .whyCard()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.medium)
        }
        .navigationTitle("Why")
        .inlineNavigationTitle()
    }

    private func narrative(_ why: TodayWhy, heading: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text(verbatim: heading)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: why.narrative)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: HealthAdviceText.disclaimer)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .whyCard(tone: why.level == .red ? .critical : .neutral)
    }

    // MARK: What weighs

    private func weighing(_ why: TodayWhy) -> some View {
        let total = Double(why.weights.map(\.weight).reduce(0, +) + why.normalWeight)
        var segments = why.weights.map {
            ProgressBar.Segment(fraction: Double($0.weight) / total, color: $0.tone.tone.accent)
        }
        if why.normalWeight > 0 {
            segments.append(.init(fraction: Double(why.normalWeight) / total, color: StatusTone.positive.accent))
        }
        let inRange = L10n.text("Other readings")
        let legend = why.weights.map(\.title) + (why.normalWeight > 0 ? [inRange] : [])
        return VStack(alignment: .leading, spacing: Spacing.small) {
            Text("What weighs").font(.headline).accessibilityAddTraits(.isHeader)
            ProgressBar(
                segments: segments, accessibilityLabel: L10n.text("What weighs"),
                accessibilityValue: legend.joined(separator: ", ")
            )
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                ForEach(why.weights) { weight in
                    legendRow(weight.title, color: weight.tone.tone.accent)
                }
                if why.normalWeight > 0 { legendRow(inRange, color: StatusTone.positive.accent) }
            }
            .accessibilityHidden(true)
        }
        .whyCard()
    }

    private func legendRow(_ title: String, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(verbatim: title).font(.footnote).foregroundStyle(.secondary)
        }
    }

    // MARK: Reasons

    private func reasonCard(_ card: TodayWhy.Card) -> some View {
        let signal = card.signal
        let tone = signal.tone.tone
        return VStack(alignment: .leading, spacing: Spacing.small) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: signal.title).font(.headline)
                Spacer()
                Text(verbatim: signal.value).font(.title3.weight(.heavy))
                if !signal.unit.isEmpty {
                    Text(verbatim: signal.unit).font(.caption).foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if let value = card.gaugeValue {
                RangeGauge(
                    value: value, scale: WeeklyLoadScale.scale, usual: WeeklyLoadScale.usual, tone: tone,
                    accessibilityLabel: spoken(signal)
                )
            } else {
                SignalTrendChart(
                    values: signal.trend, band: signal.band, tone: tone, size: .full,
                    startLabel: L10n.text("14 days ago"), endLabel: L10n.text("Today"), summary: spoken(signal)
                )
            }
            Text(verbatim: card.sentence).font(.subheadline)
            if signal.kind == .sleep { sleepContext }
            if !card.evidence.isEmpty { evidence(card) }
        }
        .whyCard(tone: tone)
    }

    /// What VoiceOver reads for the chart or gauge: the signal, how it compares and the span of the trend.
    private func spoken(_ signal: TodaySignal) -> String {
        let value = "\(signal.value) \(signal.unit)".trimmingCharacters(in: .whitespaces)
        return L10n.format("{1}, {2}, {3}. Trend over the last 14 days.", signal.title, value, signal.status)
    }

    private func evidence(_ card: TodayWhy.Card) -> some View {
        HStack(spacing: Spacing.small) {
            Text(verbatim: card.evidence)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, Spacing.small)
                .padding(.vertical, Spacing.xSmall)
                .background(Color.secondary.opacity(0.18), in: .capsule)
            if let source = card.source {
                Link("Research source", destination: source).font(.caption)
            }
        }
    }

    // MARK: In range

    private func normalSignals(_ why: TodayWhy) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text("Other readings").font(.headline).accessibilityAddTraits(.isHeader)
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 150), spacing: Spacing.small)], spacing: Spacing.small
            ) {
                ForEach(why.normal) { normal in
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text(verbatim: normal.title).font(.caption).foregroundStyle(.secondary)
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(verbatim: normal.value).font(.title3.weight(.heavy))
                            Text(verbatim: normal.unit).font(.caption).foregroundStyle(.secondary)
                        }
                        Text(verbatim: normal.baseline).font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Spacing.small + Spacing.xSmall)
                    .background(Color.secondary.opacity(0.12), in: .rect(cornerRadius: Radius.tile))
                    .accessibilityElement(children: .combine)
                }
            }
            if why.normal.contains(where: { $0.kind == .sleep }) { sleepContext }
        }
    }

    @ViewBuilder private var sleepContext: some View {
        if let text = model.sleepDurationExplanation {
            Text(verbatim: text).font(.footnote).foregroundStyle(.secondary)
            Text(HealthAdviceText.disclaimer).font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: Rows

    private func rows(_ why: TodayWhy) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(why.rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 { Divider() }
                NavigationLink {
                    detail(row)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            Text(verbatim: row.title).font(.body.weight(.semibold))
                            Text(verbatim: row.detail).font(.footnote).foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, Spacing.small)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, Spacing.xSmall)
        .background(Color.secondary.opacity(0.12), in: .rect(cornerRadius: Radius.tile))
    }

    private func detail(_ row: TodayWhy.Row) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                switch row.kind {
                case .trainingThatCounts: trainingThatCounts
                case .sourcesAndCoverage: sourcesAndCoverage
                case .furtherReading: furtherReading
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.medium)
        }
        .navigationTitle(row.title)
        .inlineNavigationTitle()
    }

    @ViewBuilder private var trainingThatCounts: some View {
        if let comparison = model.readinessRaceComparison {
            Text(verbatim: comparison).font(.subheadline).whyCard()
        }
        if let context = model.readinessTrainingContext {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text(verbatim: context.heading).font(.headline)
                ForEach(context.workouts, id: \.self) { Text(verbatim: $0).font(.subheadline) }
            }
            .whyCard()
        }
    }

    @ViewBuilder private var sourcesAndCoverage: some View {
        if let note = model.hrvCoverageNote {
            Text(verbatim: note).font(.subheadline).foregroundStyle(.secondary).whyCard()
        }
        ForEach(model.readinessSources) { source in
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text(verbatim: source.title).font(.subheadline.weight(.semibold))
                ForEach(source.details, id: \.self) {
                    Text(verbatim: $0).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            .whyCard()
        }
    }

    @ViewBuilder private var furtherReading: some View {
        ForEach(model.furtherReadings.map(ReadingLinkItem.init)) { item in
            Link(destination: item.url) {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text(verbatim: item.title).font(.subheadline.weight(.semibold))
                    Text(verbatim: item.detail).font(.footnote).foregroundStyle(.secondary)
                    if let note = item.note { Text(verbatim: note).font(.footnote).foregroundStyle(.secondary) }
                }
                .multilineTextAlignment(.leading)
            }
            .whyCard()
        }
    }
}

extension View {
    /// Draws a block of the Why screen as a card, like the ones `TodayWhyView` builds.
    func whyExtraCard() -> some View { whyCard() }
}

private extension View {
    /// The card style of the Why screen: the neutral tile, or an accent border for a reason.
    func whyCard(tone: StatusTone = .neutral) -> some View {
        Card(
            surface: AnyShapeStyle(Color.secondary.opacity(0.12)),
            border: tone == .neutral ? .clear : tone.accent.opacity(0.6),
            radius: Radius.tile
        ) { self }
    }

    @ViewBuilder func inlineNavigationTitle() -> some View {
        #if os(iOS)
            navigationBarTitleDisplayMode(.inline)
        #else
            self
        #endif
    }
}
