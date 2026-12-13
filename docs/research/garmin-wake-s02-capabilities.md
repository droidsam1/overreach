# Garmin Wake S02 — Connect IQ and Forerunner 265 capabilities

**Checked:** 2026-12-13  
**Status:** Documentation verified; compiler and hardware probes inconclusive.  
**SDK reference:** Connect IQ SDK 9.3.1, released 2026-12-08 (Garmin SDK page).  
**Device target:** Forerunner 265, Connect IQ API 5.2, 416 × 416 round AMOLED.

This is a capability map, not evidence that an overnight wake alarm works reliably. Per [#597](https://github.com/droidsam1/overreach/issues/597), simulator or API documentation cannot substitute for measurements on a real Forerunner 265. No native alarm settings are changed. Keep an independently configured native alarm during all future experiments.

## Device and API matrix

| Capability | Official support statement | Minimum level / permission | FR265 evidence | Verdict and boundary |
| --- | --- | --- | --- | --- |
| Connect IQ target | Compatible Devices lists FR265 at API 5.2, 416 × 416, round AMOLED. | CIQ 5.2 | Listed directly. | **Verified (docs):** target is supported. Confirm firmware and runtime behavior on device. |
| Device app / widget / watch face | Manifest supports `watch-app`, `widget`, `watchface`, `datafield`, and `audio-content-provider-app`; app type controls API access. | Type dependent | FR265 supports CIQ 5.2; API docs list it for Background and SensorHistory. | **Verified (docs):** implement an offline wake flow as a device app (Garmin terminology: `watch-app`) or widget, not a data field. Exact background attention behavior remains unverified. |
| Background service | `Toybox.Background` supports temporal, sleep, wake, steps and other event registrations. The module's device list includes FR265. | API 2.3.0; `Background` permission | FR265 appears in Supported Devices. | **Verified (docs):** framework is present. Callback scheduling, preemption, lifecycle and sleep-mode behavior need on-watch tests. |
| Temporal scheduling | One temporal event at a time; moment or recurring duration; cannot schedule under five minutes after the last temporal event. Past moments trigger immediately. | API 2.3.0 | API level is above requirement. | **Verified (docs):** five minutes is a minimum, not a timing guarantee. Jitter, skipped callbacks, reboot and low-battery cases are unmeasured. |
| Background execution | Garmin's Background Services guide states background work can be terminated to free memory and must exit within 30 seconds; background-annotated code is needed. | API 2.3.0; `(:background)` annotations | Applies by API level, but device result untested. | **Verified (docs):** design callback as short, preemptible work. Runtime cap and pressure behavior still need direct device reproduction. |
| Sleep / configured wake event | `registerForSleepEvent()` and `registerForWakeEvent()` use the sleep/wake times configured on the device. | API 2.3.0 | FR265 is in Background module supported list. | **Verified (docs):** hooks exist. They do not set or modify native times, and do not establish alarm delivery. |
| Application wake request | `requestApplicationWake(message)` asks for confirmation to open the app; only widget/device-app background tasks; ignored by watch faces; dialog appears after service exit. | API 2.3.0 | FR265 supported by Background. | **Verified (docs):** this is a confirmation prompt, not an unattended alarm. |
| Sensor history: HR | `getHeartRateHistory` returns recent timestamped samples; cadence and available history are device dependent and data is bounded up to power cycle. | API 2.1.0; `SensorHistory` permission | FR265 appears in SensorHistory device list. | **Verified (docs):** API surface exists. Actual sampling cadence, sleep coverage, freshness and depth on this watch are unknown. |
| Sensor history: stress | `getStressHistory` returns recent sensor samples; interval and data availability are device dependent. | API 2.1.0; `SensorHistory` permission | FR265 appears in SensorHistory device list. | **Verified (docs):** API surface exists. Actual overnight history is unknown. |
| Sensor history: Body Battery | `getBodyBatteryHistory` returns recent sensor samples; interval and data availability are device dependent. | API 2.1.0; `SensorHistory` permission | FR265 appears in SensorHistory device list. | **Verified (docs):** API surface exists. Actual overnight history is unknown. |
| Raw HRV, accelerometer history, sleep stages | No HRV history getter appears in the current SensorHistory module reference; the documented history methods cover HR, stress, Body Battery and other listed metrics. No inference is made that another private API cannot exist. | Not established by reviewed public API | Not demonstrated. | **Unsupported by reviewed public API:** do not assume these inputs exist. Verify separately on the device and against current docs before planning around them. |
| Notifications | `Toybox.Notifications.showNotification` pushes a notification; module requires `Notifications` permission and is API 5.1.0. | API 5.1.0; `Notifications` permission | FR265 is explicitly listed in the module's Supported Devices. | **Verified (docs):** module is supported. Background delivery, vibration/audio, DND, sleep mode, acknowledgement and reliability still require hardware tests. |
| Attention tones / vibration | `Toybox.Attention` exposes `playTone` and `vibrate`, but Garmin warns device support varies and recommends `has` checks. Garmin notes Forerunner devices do not support vibration patterns (only fixed duty cycle). | API 1.0.0; type/runtime availability varies | FR265 is explicitly listed for `playTone` and `vibrate`. | **Verified (docs):** methods are listed for FR265. Actual background behavior and response under sleep mode/DND are untested; no pattern control on Forerunner. |
| Permissions | Module use that exposes user data or communications needs manifest permission. Relevant IDs are `Background`, `SensorHistory`, `Notifications`; app type also gates APIs. | Requested in manifest | Product access still requires build/install verification. | **Verified (docs):** manifest permissions are necessary, not proof of device behavior. |
| Native alarm mutation | The reviewed public API surface documents a configured-wake event and application-wake confirmation request, but no API to create/change a native alarm was found. | None found | Not demonstrated. | **No supported mutation API identified:** no automatic changes to native alarm settings. |

## Minimal Monkey C compiler probe

The probe project in [`garmin-wake-s02-probe`](garmin-wake-s02-probe/) is isolated research code. It targets the FR265, uses the current SDK reference (9.3.1), asks the compiler to resolve Background + SensorHistory + Notifications + Attention together, and includes a short background service. It does not attempt to claim delivery or sensor availability.

Reproduce on a machine with Garmin's Connect IQ SDK Manager and the 9.3.1 SDK installed:

1. In `manifest.xml`, use Monkey C: Edit Products to select only `fr265` and verify the generated product identifier against the installed device definitions.
2. Verify the manifest target is `<iq:product id="fr265" />`, minimum API is 5.2.0, and `Background`, `SensorHistory`, and `Notifications` permissions are listed.
3. Generate a developer key using Garmin's documented tooling, then from the probe directory run `monkeyc -o WakeProbe.prg -d fr265 -f monkey.jungle -y <path-to-developer-key>` (or invoke `monkeyc.exe` by its full path inside the installed SDK's `bin` directory). Save the exact command (with the key path redacted), compiler version, target device identifier and complete output next to this document. The compiler needs the installed SDK's API and device definitions.
4. Repeat with minimum API 5.1.0 to check which product filters the SDK applies; FR265's published compatible level is 5.2.
5. Install/run on a physical FR265 for actual runtime probes. A simulator-only build is not hardware evidence.

### Probe result (this checkout)

| Probe | Procedure / expected observation | Result | Limitation |
| --- | --- | --- | --- |
| Compiler baseline | Compile `src/WakeProbe.mc` for `fr265` using CIQ SDK 9.3.1; resolve all imported APIs, permission declarations and `(:background)` references. | **Inconclusive — not run.** No `monkeyc` command, Garmin Connect IQ SDK files, SDK environment variables, or installed Garmin SDK directories were present in this Windows environment on 2026-12-13. Java 22 is installed. | Garmin's documented setup uses SDK Manager and a Connect account login. No credentials/session or installed SDK was available in this environment, so compiler acceptance cannot be asserted. This is an explicit handoff, not a successful compile. |
| Simulator callback | Trigger temporal/sleep/wake events, inspect callback logging and API presence. | **Not run.** | Simulator cannot substitute for hardware. |
| FR265 device support | Install debug package; query method presence and retrieve timestamped history for HR, stress and Body Battery overnight. | **Not run.** No hardware or firmware details recorded. | Cadence, availability, history depth and background permission still unknown. |
| Background notification / Attention | Trigger from a background callback in normal, sleep and DND modes; log event, timestamp, visible alert, vibration/tone, user interaction and app state. | **Not run.** | No conclusions about wake effectiveness or alarm reliability. |

## Minimal hardware experiment procedure for S03–S07

On a real FR265, record the exact model, firmware, SDK/device definition version, app build hash, phone connection and sleep/DND configuration. Use a short, timestamped local log with no personal exports. Separately test: (a) one-shot temporal moments and repeated five-minute events over an overnight window; (b) configured sleep/wake events; (c) background process killed/restarted, app closed, reboot, low battery and competing activity; (d) HR/stress/Body Battery sample timestamps, spacing, missing intervals and depth; (e) foreground and background Notification/Attention paths, interaction and DND/sleep mode; (f) disconnected phone/no internet; (g) battery before/after and native sleep/HRV/Body Battery results. Keep the native backup alarm set manually throughout. Publish raw anonymized event logs and a reproducible procedure. Mark each result verified, unsupported or inconclusive.

## Capability summary

The documentation supports investigating a Connect IQ device app with background events and access to recent HR, stress and Body Battery samples on FR265. It does **not** establish deterministic callback timing, raw HRV or stage access, or a reliable autonomous alert during sleep/DND. API-level compatibility is an eligibility signal only. Until the compiler probe and on-watch experiments are complete, choose no autonomous alarm architecture and make no reliability claim.

## Sources checked 2026-12-13

- Garmin [Connect IQ overview and SDK 9.3.1](https://developer.garmin.com/connect-iq/overview/) (updated 2026-12-08).
- Garmin [Get the SDK](https://developer.garmin.com/connect-iq/sdk/) (SDK Manager, login/setup and SDK download instructions).
- Garmin [Compatible Devices](https://developer.garmin.com/connect-iq/compatible-devices) (FR265 API 5.2, screen details).
- Garmin [Manifest and Permissions](https://developer.garmin.com/connect-iq/core-topics/manifest-and-permissions) (app types, API minimum and permissions).
- Garmin [App Types and API availability](https://developer.garmin.com/connect-iq/connect-iq-basics/app-types/).
- Garmin [Background Services](https://developer.garmin.com/connect-iq/articles/core-topics/Backgrounding.html) (events, background code, preemption and service lifetime).
- Garmin [Toybox.Background API](https://developer.garmin.com/connect-iq/api-docs/Toybox/Background.html) (FR265 in device list, temporal interval, sleep/wake registration, requestApplicationWake).
- Garmin [Toybox.SensorHistory API](https://developer.garmin.com/connect-iq/api-docs/Toybox/SensorHistory.html) (FR265 in supported devices, available history methods and device-dependent cadence/depth).
- Garmin [Toybox.Notifications API](https://developer.garmin.com/connect-iq/api-docs/Toybox/Notifications.html) (5.1 API floor, permission and showNotification).
- Garmin [Getting the User's Attention](https://developer.garmin.com/connect-iq/articles/core-topics/Getting_the_Users_Attention.html) and [Toybox.Attention API](https://developer.garmin.com/connect-iq/api-docs/Toybox/Attention.html) (tone/vibration availability caveat).
- Garmin [Monkey C command line and Jungle reference](https://developer.garmin.com/connect-iq/reference-guides/jungle-reference/) (compiler `-d`, `-f`, `-o` usage).

