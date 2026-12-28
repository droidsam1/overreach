import DesignSystem
import PresentationKit
import SwiftUI
import TodayPresentation

struct TodayForecastView<Settings: View>: View {
    let model: TodayForecastModel
    let onDiagnostics: ((UUID) -> Void)?
    @ViewBuilder let settings: () -> Settings

    var body: some View {
        List {
            if let warning = model.warningText {
                Section {
                    Text(verbatim: warning)
                    if let id = model.diagnosticAttemptID, let onDiagnostics {
                        Button("View diagnostic details") { onDiagnostics(id) }
                    }
                }
            }
            if model.isConfigured {
                forecast
            } else {
                Section {
                    Text("Choose a weather provider to see a forecast for running and walks.")
                    NavigationLink {
                        settings()
                    } label: {
                        Label("Set up weather", systemImage: "key")
                    }
                }
            }
        }
        .navigationTitle("Weather today")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await model.load() }
        .refreshable { await model.load(forceRefresh: true) }
    }

    @ViewBuilder private var forecast: some View {
        if model.area != nil {
            if model.hours.isEmpty {
                if model.isLoading {
                    LoadingState("Loading…")
                } else if model.warningText == nil && model.toolbarState != .noRemainingForecast {
                    Text("The forecast is unavailable. Try refreshing later.")
                }
            } else {
                if let updated = model.updatedText {
                    Text(verbatim: updated).font(.footnote).foregroundStyle(.secondary)
                }
                if model.forecastIsStale {
                    Text("Forecast may be stale").font(.footnote).foregroundStyle(.secondary)
                }
                runAdvice
                windows("Likely dry", model.dryWindows, symbol: "drop.degreesign.slash")
                windows("Clear or mostly sunny", model.sunnyWindows, symbol: "sun.max")
                Section("Hourly forecast") {
                    ForEach(model.hours) { hour in hourRow(hour) }
                }
                Section {
                    if let note = model.resolutionNote {
                        Text(verbatim: note).foregroundStyle(.secondary)
                    }
                    if let url = model.attributionURL {
                        Link(destination: url) { Text(verbatim: model.attributionTitle) }
                    }
                }
            }
        }
        Section {
            Button {
                Task { await model.useCurrentArea() }
            } label: {
                Label("Use my approximate location", systemImage: "location")
            }
            .disabled(model.isLocating)
            if model.isLocating { LoadingState("Finding your area…") }
            if model.locationUnavailable {
                Text("Location unavailable. Check location access in iPhone Settings and try again.")
                    .foregroundStyle(.secondary)
            }
            if model.area != nil {
                Button("Remove saved area", role: .destructive) { Task { await model.removeArea() } }
                    .disabled(model.isLocating)
            }
        } footer: {
            Text("Overreach saves a coarse area for the forecast. Update it if you move to another area.")
        }
    }

    private var runAdvice: some View {
        Section(
            header: Text("Plan a run"),
            footer: Text(
                "These estimates use conditions throughout the full run. Unknown air quality is not treated as good."
            ),
            content: {
                DatePicker(
                    "Available from", selection: availabilityBinding(isStart: true), displayedComponents: .hourAndMinute
                )
                DatePicker(
                    "Available until", selection: availabilityBinding(isStart: false),
                    displayedComponents: .hourAndMinute
                )
                Picker("Run duration", selection: durationBinding) {
                    ForEach([30, 45, 60, 90, 120], id: \.self) { minutes in
                        Text(verbatim: L10n.format("{1} minutes", String(minutes)))
                            .tag(minutes)
                    }
                }
                if model.recommendedRunWindows.isEmpty {
                    Text("No full-run weather window is available in this period.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.recommendedRunWindows) { suggestion in
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            Text(verbatim: "\(suggestion.start.formatted(.dateTime.hour().minute())) – "
                                 + suggestion.end.formatted(.dateTime.hour().minute()))
                                .font(.headline)
                            Text(verbatim: suggestion.recommendation)
                            Text(verbatim: suggestion.mainFactor).font(.footnote).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
        })
    }

    private func availabilityBinding(isStart: Bool) -> Binding<Date> {
        Binding(
            get: {
                (isStart ? model.runAvailabilityStart : model.runAvailabilityEnd) ?? .now
            },
            set: { value in
                let start = isStart ? value : (model.runAvailabilityStart ?? .now)
                let end = isStart ? (model.runAvailabilityEnd ?? .now.addingTimeInterval(12 * 3_600)) : value
                model.setRunAvailability(start: start, end: end, durationMinutes: model.plannedRunDurationMinutes)
            }
        )
    }

    private var durationBinding: Binding<Int> {
        Binding(
            get: { model.plannedRunDurationMinutes },
            set: { minutes in
                guard let start = model.runAvailabilityStart, let end = model.runAvailabilityEnd else { return }
                model.setRunAvailability(start: start, end: end, durationMinutes: minutes)
            }
        )
    }

    @ViewBuilder private func windows(
        _ title: LocalizedStringKey, _ windows: [TodayForecastModel.Window], symbol: String
    ) -> some View {
        if !windows.isEmpty {
            Section(title) {
                ForEach(windows) { window in
                    Label {
                        let start = window.start.formatted(.dateTime.hour().minute())
                        let end = window.end.formatted(.dateTime.hour().minute())
                        Text(verbatim: "\(start) – \(end)")
                    } icon: {
                        Image(systemName: symbol).accessibilityHidden(true)
                    }
                }
            }
        }
    }

    private func hourRow(_ hour: TodayForecastModel.Hour) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
            WeatherSymbol(systemName: hour.symbol, tone: hour.sky?.tone ?? .cloudy)
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text(hour.id, format: .dateTime.hour().minute()).font(.headline)
                if let conditions = hour.conditions {
                    Text(conditions).foregroundStyle(.secondary)
                }
                if let note = hour.heatNote {
                    Text(note).font(.footnote)
                }
                if let precipitation = hour.precipitation {
                    Text(precipitation).foregroundStyle(.secondary)
                }
                if let airQuality = hour.airQuality {
                    Text(airQuality).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: Spacing.small)
            if let temperature = hour.temperature { Text(temperature).monospacedDigit() }
        }
        .accessibilityElement(children: .combine)
    }
}

extension TodayForecastModel.Sky {
    var tone: WeatherTone {
        switch self {
        case .clear: .clear
        case .clearNight: .clearNight
        case .partlyCloudy: .partlyCloudy
        case .partlyCloudyNight: .partlyCloudyNight
        case .cloudy: .cloudy
        case .rain: .rain
        case .thunderstorm: .thunderstorm
        case .snow: .snow
        case .fog: .fog
        }
    }
}

/// The weather button of the Today toolbar: grey when weather is not set up, coloured with the temperature when a
/// forecast is shown, and a small progress or warning badge while loading or when the forecast failed.
struct TodayWeatherToolbarLabel: View {
    let model: TodayForecastModel

    var body: some View {
        HStack(spacing: Spacing.xSmall) {
            switch model.toolbarState {
            case .notConnected, .needsArea, .noRemainingForecast:
                WeatherSymbol(systemName: "cloud.sun", tone: .muted)
            case .loading:
                WeatherSymbol(systemName: "cloud.sun", tone: .muted)
                ProgressView().controlSize(.mini)
            case .unavailable:
                WeatherSymbol(systemName: "cloud.sun", tone: .muted)
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption2)
                    .foregroundStyle(StatusTone.caution.accent)
                    .accessibilityHidden(true)
            case .ready:
                WeatherSymbol(systemName: model.toolbarSymbol, tone: model.toolbarSky?.tone ?? .cloudy)
                if let temperature = model.toolbarTemperature {
                    Text(temperature).monospacedDigit()
                }
            }
        }
    }
}
