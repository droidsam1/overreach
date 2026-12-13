# 0046 — Weather providers: OpenWeather for distribution, Open-Meteo isolated

- **Status:** Accepted
- **Date:** 2026-11-25

## Context

Weather (Today forecast, dry and sunny windows, weather of Garmin runs) only worked with OpenWeather One Call. One
Call needs the user's own key and a separate subscription with payment details, so people without a card had no
weather at all. Overreach has no backend and keeps keys on the device (AGENTS.md), so every provider is called
straight from the phone.

Checked on the official pages (25 Nov 2026):

- **Open-Meteo.** No key, account or card. The free API is for non-commercial use (no subscriptions, ads or
  commercial products), under 10,000 calls a day (5,000 an hour, 600 a minute), data under CC BY 4.0. The forecast
  API gives hourly `temperature_2m`, `precipitation_probability`, `weather_code` (WMO) and `is_day`. The archive
  API (`archive-api.open-meteo.com`) serves the same variables except the precipitation probability; the terms page
  does not treat it separately and the docs say a key is only needed for commercial use. Its servers log IP
  addresses and the requested coordinates for up to 90 days.
- **OpenWeather free plan.** `/data/2.5/forecast` (5 days, 3-hour steps) is included in the free plan with 60
  calls a minute. One Call (the code uses the 4.0 timeline endpoint) is pay-per-call with the first 1,000 calls a
  day free and needs a card.

## Decision

1. The shipping distribution selects **OpenWeather One Call** or **OpenWeather free key** based on the saved key and the
   person's setup. Settings explains setup, card, resolution, past-run access and applicable terms.
2. The Open-Meteo implementation remains isolated for non-commercial builds, but the shipping distribution does not
   route requests to its hosted Free API. Existing saved Open-Meteo selections migrate to OpenWeather and require the
   person to provide their own key. The approximate area leaves the device only after the person configures weather
   and asks for a forecast.
3. OpenWeather keys are validated with One Call first; a refusal (401 or 403) falls back to the free forecast.
   The detected mode selects the provider and is shown in settings with a hint to upgrade. Free mode returns no
   past-run weather, with no error.
4. OpenWeather free forecasts include hourly/coarse weather and AQI data when available. AQI uses OpenWeather's own
   1 to 5 scale, is shown with provider attribution, and is never represented as the European AQI.
5. Every screen that shows OpenWeather data displays visible attribution and a link to OpenWeather; the UI uses a
   cloud symbol as a compact wordmark substitute. Every screen that shows Open-Meteo data links to Open-Meteo.com.
## Consequences

- People without a card get weather with no setup. Overreach must stay non-commercial (no subscriptions or ads) to
  keep using the free Open-Meteo API; commercial use would need a paid plan or another provider.
- OpenWeather receives the user's IP address and coarse area when a forecast is requested; this is disclosed in Settings.
- Runs from the last seven days read the forecast API's `past_days`, because the archive lags by days.
- Open-Meteo history has no precipitation probability, so past-run weather never shows one.
- Adding a provider means a `WeatherSource` implementation, a `WeatherProvider` case with its limitations and an
  attribution link.
