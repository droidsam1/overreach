# Garmin Wake prior art audit

**Audit date:** 2026-12-13  
**Scope:** #598 / Garmin Wake S01. Public repository and issue metadata/source-tree audit. No Connect IQ SDK build or watch test was performed. Findings below distinguish repository claims from independently reproduced behavior.

## Summary

The audit found useful examples and one relevant reported failure, but no independently reproduced proof of a reliable closed-app alarm on a Forerunner 265.

- Garmin's official examples are the clearest reusable reference for Connect IQ project structure and APIs. They do not demonstrate an offline smart alarm.
- Sleep as Android's repository is a phone/watch integration with Android, Garmin watch sources and releases. It is not evidence that a standalone app can wake offline. No repository-level license declaration was exposed in GitHub metadata/tree during this audit; review per-file licensing before reuse.
- `juanto121/garmin-sleep-stage-aware-alarm` has detailed design/specs, but its README says the implementation is in progress and has not been validated on real nights. At the audited commit its tree contains no `source/`, `manifest.xml`, `monkey.jungle`, `Makefile`, or tests. The README's claimed project structure and build instructions therefore do not match that pinned tree. Its proposed foreground-only app behavior is a hypothesis, not a result.
- `wet-sand/garmin-alarm` contains only `README.md` and `LICENSE`; there is no app source to inspect or build.
- CIQQA-4848 is a useful, reproducible report for an Instinct 3 Solar 45 mm on firmware 15.19 / SDK 9.3.0. It is marked **Acknowledged**, not fixed or confirmed as generally applicable. The attached minimal source/PRG and reported results concern that device, not FR265.
- No evidence found in this audit establishes a native alarm mutation API available to Connect IQ apps. Do not design around one without official documentation or device validation.

## Pinned source matrix

Pins are full commit SHAs from GitHub's `commits/HEAD` endpoint on the audit date. A pin freezes the audited snapshot; branches may have moved since.

| Source (pinned) | License / source paths | What the source says or contains | Build/reproduction status and verdict |
|---|---|---|---|
| [Garmin `connectiq-apps`](https://github.com/garmin/connectiq-apps/tree/e26454bff1ab9f9e04dce20b7f6b6d2f9cd7155c) — `e26454bff1ab9f9e04dce20b7f6b6d2f9cd7155c` | Apache-2.0 at repo root. Example projects under `audio-provider/`, `barrels/`, `datafields/`, `device-apps/`, `watchfaces/`, `widgets/`; e.g. `audio-provider/monkeymusic/manifest.xml` and `source/`. | Officially maintained Connect IQ reference examples and libraries. Useful for API/project patterns, not an alarm implementation or proof of background alert behavior. | Source tree and root license checked through GitHub API. SDK build not attempted. **Verified** as a public source/reference repository; alarm capability **not established**. |
| Urbandroid [Sleep as Android Garmin Addon](https://github.com/urbandroid-team/Sleep-as-Android-Garmin-Addon/tree/721e4abb83f5d77715292c56aaecbeddcbf10479) — `721e4abb83f5d77715292c56aaecbeddcbf10479` | Android source under `SleepGarmin-android/`; watch apps under `SleepGarmin-watch/` and `SleepGarmin-watch2/`, with `manifest.xml`, `monkey.jungle`, resource folders and releases. GitHub API reported no SPDX license; no root `LICENSE` appeared in the audited tree. | README describes code for both Android and Garmin sides of the Sleep as Android smartwatch integration. This is relevant prior art for phone/watch transport and integration. It does not show standalone, disconnected wake behavior. | Tree and README inspected. No license grant inferred from public availability; no build attempted. **Verified** integration source exists; offline alarm behavior **unsupported by this source**. |
| [`garmin-sleep-stage-aware-alarm`](https://github.com/juanto121/garmin-sleep-stage-aware-alarm/tree/df67ef5bee0fd7437fd039013ddf86575a1868a7) — `df67ef5bee0fd7437fd039013ddf86575a1868a7` | MIT. At this pin: `README.md`, `openspec/changes/add-smart-sleep-alarm/{design.md,proposal.md,tasks.md,specs/...}`; no app `source/`, manifest, jungle, Makefile, or test tree. | README targets Forerunner 945 and describes an intended offline, foreground-resident app with sensor sampling and a deadline alarm. It explicitly labels the work early development and says it has not been validated on real nights. README build commands point to files absent from this tree. | Reproduced by pinned recursive tree inspection; `make build` cannot be run from this tree because there is no Makefile/project source. No implementation/build/device result exists at this pin. **Verified** as design/spec lead only; implementation and claims **inconclusive**. |
| [`wet-sand/garmin-alarm`](https://github.com/wet-sand/garmin-alarm/tree/e85c792df4ab311200e3d7c96faa89b596160805) — `e85c792df4ab311200e3d7c96faa89b596160805` | MIT. Tree has only `README.md` and `LICENSE`. | README claims an alarm based on Garmin sleep data and lists features, but provides no implementation or test evidence. | Recursive tree inspection confirms no source, manifest or build configuration. **Verified** repository exists; capability/buildability **unsupported** at this pin. |
| [`garmin-shake-detector`](https://github.com/geminixandroid/garmin-shake-detector/tree/2bac8a0761aa640de08ae1bd4a2b32a09748f10a) — `2bac8a0761aa640de08ae1bd4a2b32a09748f10a` | GPL-3.0. `manifest.xml`, `source/ShakeDetector*.mc`, README. | Actual Monkey C app/source is available and may illustrate sensor/project patterns. It is a shake detector, not a sleep alarm. | Source tree and license confirmed; no SDK build attempted. **Verified** source lead; no wake behavior established. GPL-3.0 is a material reuse constraint. |
| [`garmin-connectiq-devkit`](https://github.com/bayville/garmin-connectiq-devkit/tree/05de758ceb57f87881cef56d8f3437fac45b0c4f) — `05de758ceb57f87881cef56d8f3437fac45b0c4f` | MIT. README, examples and license. | Developer tooling/examples, not alarm behavior evidence. | Repository metadata/tree checked; no build attempted. **Verified** tooling lead only. |
| [`douglasr/connectiq-samples`](https://github.com/douglasr/connectiq-samples/tree/52186a2974a221626535b6fb3369ff821c33c2e8) — `52186a2974a221626535b6fb3369ff821c33c2e8` | No single repository license: README assigns licensing to each contributor/project; individual folders may include their own license. Contains `apps/`, `datafields/`, `libraries/`, `snippets/`, `watchfaces/`, `widgets/`. | Unofficial community samples. Any reuse needs path-level source and license review; repository README explicitly says it is not Garmin-sanctioned. | Tree/README checked; no build attempted. **Verified** community lead, not blanket-licensed reusable code. |
| [`WakeWise`](https://github.com/JleviEderer/WakeWise/tree/b03826764ff44d8ac6d56861febff18982b96a3b) — `b03826764ff44d8ac6d56861febff18982b96a3b` | No SPDX license reported and no root license file in audited tree. `src/` is TypeScript/React Native; `supabase/functions/garmin-oauth-callback` and `garmin-webhook` exist. | Despite its project description, the tree is a phone/cloud-oriented app with Garmin OAuth/webhooks, not a Connect IQ watch app. README's privacy wording is internally inconsistent: it says local-only data while also describing a user-owned Supabase instance. | Tree and README reviewed; no app build attempted. **Verified** as not reusable Connect IQ watch code; alarm claims not applicable to standalone FR265. |

## CIQQA-4848 report

Garmin forum item [CIQQA-4848](https://forums.garmin.com/developer/connect-iq/i/bug-reports/instinct-3-solar-45mm-notifications-shownotification-from-a-background-service-shows-nothing-works-in-foreground) was read on 2026-12-13. The post includes a downloadable [minimal reproducer](https://forums.garmin.com/developer/connect-iq/i/bug-reports/instinct-3-solar-45mm-notifications-shownotification-from-a-background-service-shows-nothing-works-in-foreground) and reports:

- Device/firmware: Instinct 3 Solar 45 mm, 15.19; SDK 9.3.0.
- Foreground `Notifications.showNotification()` reportedly displays and vibrates.
- A five-minute temporal event is reported to execute, but its background `showNotification()` produces no visible alert/vibration.
- `Background.requestApplicationWake()` reportedly displays a prompt without tone/vibration.
- Garmin's status on the report is **Acknowledged**. A forum reply suggests handing data back via `Background.exit()` / `onBackgroundData()` for foreground handling, which does not satisfy the closed-app case described by the reporter.

These are source-reported results, not independently reproduced here. This model and firmware differ from Forerunner 265. The report raises a credible risk and supplies a reproduction artifact, but leaves FR265 applicability, current firmware status and any device-specific variation **inconclusive**. Do not generalize it into a verified FR265 limitation.

## Reproduction protocol

This procedure reproduces the **audit of public evidence**, not watch behavior:

1. Read the repo commit with `gh api repos/OWNER/REPO/commits/HEAD --jq .sha` and record the full SHA and UTC/date accessed.
2. Read license metadata with `gh api repos/OWNER/REPO --jq '[.default_branch,.license.spdx_id]'` and inspect the pinned recursive tree using `gh api 'repos/OWNER/REPO/git/trees/SHA?recursive=1' --jq '.tree[].path'`.
3. Open the README and any relevant source/spec/manifest by commit permalink. Compare advertised project paths/build commands with files actually present at that commit.
4. For CIQQA-4848, open the report and status history, record device/firmware/SDK, and inspect its attached ZIP. The post is the report author's observation; neither the report nor simulator behavior substitutes for a physical FR265 test.
5. To test a candidate later, install the exact Connect IQ SDK/device profiles declared by its pinned project, run its documented build/tests, then repeat on FR265 hardware while recording SDK, firmware, app state, phone/network state, expected and observed timestamps, raw logs, alert modality and failure cases. Keep an independently configured native backup alarm.

## Reuse and residual uncertainty

- Candidate code for reuse: Garmin official samples under Apache-2.0, after selecting a specific file and verifying its notice; MIT `garmin-alarm` currently contributes no code, while the MIT sleep-stage repo contributes design/spec text only at its audited pin. Review every source file's license in community sample collections. Do not import GPL-3.0 shake-detector code without an explicit compatibility decision. No reuse grant was inferred for projects without a declared license.
- No executable candidate alarm was built here; no local simulator, device, overnight battery or native sleep interference result was collected. This is an evidence audit only.
- Current assessment for the epic: prior art supports investigating foreground-resident sensing and phone-assisted transport as separate architecture candidates. It does not establish a reliable background alert, FR265 sensor access, or an acceptable battery profile. Those remain for the dependent hardware/capability issues.

