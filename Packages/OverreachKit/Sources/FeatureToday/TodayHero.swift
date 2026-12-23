import DesignSystem
import Domain
import PresentationKit
import SwiftUI
import TodayPresentation

extension ReadinessLevel {
    /// How each readiness level looks on Today.
    var tone: StatusTone {
        switch self {
        case .green: .positive
        case .amber: .caution
        case .red: .critical
        case .unknown: .neutral
        }
    }
}

extension TodayDone.Activity {
    /// The palette colour of what was done today.
    var kind: ActivityKind {
        switch self {
        case .strength: .strength
        case .run: .run
        case .rest: .rest
        }
    }
}

/// The hero card of Today: ring, badge, verdict and one reason, the signal tiles and the primary action
/// (`docs/design/today-visual.md`, ADR-0042). `action` is the button (or the deload proposal) of the next action.
struct TodayHero<Action: View>: View {
    let model: TodayModel
    let done: TodayDone?
    let continuing: TodayModel.WorkoutContinuation?
    let openWhy: () -> Void
    @ViewBuilder let action: Action

    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage(HeroMetrics.celebratedDayKey) private var celebratedDay = ""
    @State private var celebrates = false

    private var displayedTitle: String {
        switch model.nextAction(continuing: continuing) {
        case .continueWorkout(.resume): L10n.text("Resume workout")
        case .continueWorkout(.reviewDraft): L10n.text("Review saved workout")
        default: model.heroTitle
        }
    }

    private var displayedReason: String {
        switch model.nextAction(continuing: continuing) {
        case .continueWorkout(.resume): L10n.text("Your current workout is still in progress.")
        case .continueWorkout(.reviewDraft): L10n.text("Review the saved workout before starting another session.")
        default: model.heroReason
        }
    }

    /// Once the day is done, the colour of what was done (neutral ink for a mixed day); otherwise the readiness tone.
    private var tone: StatusTone {
        guard let done else { return model.readinessLevel.tone }
        return .completed(done.activity?.kind)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            Card(tone: tone) {
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    summary
                    if let notice = model.symptomAdviceNotice {
                        Text(verbatim: notice).font(.caption).foregroundStyle(.secondary)
                    }
                    if let done {
                        TodayDoneSummary(done: done, tone: tone)
                    } else {
                        signals
                        action
                    }
                }
            }
            if done?.sessions.isEmpty != false {
                TodayRecordedWorkSummary(done: model.completedTrainingToday)
            }
        }
        .haptic(.completed, trigger: celebrates) { _, new in new }
        .onAppear(perform: celebrateFirstTime)
    }

    /// The first time the done state appears on a day: the ring fills (it always does, unless Reduce Motion is on)
    /// and a success haptic plays. Stored per device in `UserDefaults`, so it is not part of backups.
    private func celebrateFirstTime() {
        guard done != nil else { return }
        let today = Date.now.formatted(.iso8601.year().month().day())
        guard celebratedDay != today else { return }
        celebratedDay = today
        celebrates = true
    }

    /// Ring beside the verdict; at accessibility text sizes the ring sits above it so the verdict keeps the width.
    private var summaryLayout: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.medium))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.medium))
    }

    private var summary: some View {
        summaryLayout {
            ReadinessRing(tone: tone, accessibilityLabel: done?.title ?? model.readinessTitle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.small) {
                if let done {
                    Text(verbatim: done.title)
                        .accessibilityIdentifier("today.verdict")
                        .font(.title2.weight(.heavy))
                        .accessibilityAddTraits(.isHeader)
                    if let advice = model.symptomAdvice {
                        Text(verbatim: advice).font(.subheadline)
                        Text(verbatim: model.heroReason).font(.subheadline).foregroundStyle(.primary)
                    } else if model.nextAction == .trainedToday {
                        Text(displayedTitle).font(.subheadline).foregroundStyle(.primary)
                    } else if model.nextAction == .reviewRun, !model.runLinkSuggestions.isEmpty {
                        Text(displayedTitle).font(.subheadline).foregroundStyle(.primary)
                        Text(displayedReason).font(.subheadline).foregroundStyle(.primary)
                    }
                    if let pain = model.visiblePainGuidance {
                        if model.symptomAdvice == nil {
                            Text(verbatim: pain.reason).font(.subheadline).foregroundStyle(.primary)
                        }
                        painLink(pain)
                    }
                } else {
                    StatusBadge(title: model.readinessTitle, tone: tone).accessibilitySortPriority(1)
                    Text(displayedTitle)
                        .accessibilityIdentifier("today.verdict")
                        .font(.title2.weight(.heavy))
                        .accessibilityAddTraits(.isHeader)
                        .accessibilitySortPriority(3)
                    Text(displayedReason).font(.subheadline).foregroundStyle(.primary)
                        .accessibilitySortPriority(2)
                    if let pain = model.visiblePainGuidance { painLink(pain) }
                }
                if let pending = model.pendingRotationSummary {
                    Text(verbatim: pending).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
        }
    }

    /// The way from the hero's pain reason to the full guidance under Why; the text link keeps a 44 pt target.
    private func painLink(_ pain: PainGuidanceCard) -> some View {
        Button(action: openWhy) {
            HStack(spacing: Spacing.xSmall) {
                Text(verbatim: pain.linkTitle)
                Image(systemName: "chevron.right").imageScale(.small).accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(pain.emphasis == .urgent ? StatusTone.critical.accent : tone.accent)
    }

    @ViewBuilder private var signals: some View {
        let signals = model.signals
        if !signals.isEmpty {
            SignalTileRow {
                ForEach(signals) { signal in
                    SignalTile(
                        title: signal.title, value: signal.value, unit: signal.unit.isEmpty ? nil : signal.unit,
                        status: signal.status, tone: signal.tone.tone, emphasized: signal.isLeading,
                        accessibilityLabel: [signal.title, "\(signal.value) \(signal.unit)", signal.status]
                            .joined(separator: ", "),
                        action: openWhy
                    )
                }
            }
        }
    }
}

/// A card of the same size while Today loads, so the screen does not jump when the verdict arrives.
struct TodayHeroPlaceholder: View {
    let completed: TodayDone?

    init(completed: TodayDone? = nil) {
        self.completed = completed
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            Card(tone: .neutral) {
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    HStack(alignment: .top, spacing: Spacing.medium) {
                        Circle().frame(width: 88, height: 88)
                        VStack(alignment: .leading, spacing: Spacing.small) {
                            Text(verbatim: String(repeating: "•", count: 6))
                            Text(verbatim: String(repeating: "•", count: 20)).font(.title2.weight(.heavy))
                            Text(verbatim: String(repeating: "•", count: 48)).font(.subheadline)
                        }
                    }
                    RoundedRectangle(cornerRadius: Radius.tile).frame(height: 96)
                    RoundedRectangle(cornerRadius: Radius.tile).frame(height: 48)
                }
            }
            .redacted(reason: .placeholder)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Loading Today…"))
            .accessibilityAddTraits(.updatesFrequently)
            TodayRecordedWorkSummary(done: completed)
        }
    }
}

enum HeroMetrics {
    /// `UserDefaults` key of the last day the done state was celebrated (per device, not in backups).
    static let celebratedDayKey = "today.donecelebrated.day"
}
