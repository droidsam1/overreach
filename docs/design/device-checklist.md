# Short iPhone device checks

Add a `Device check` section using the format below. Give each action one observable result and
assign whole minutes. Reserve zero for setup that must happen before the timed session. The
generator reads open issues in number order and stops before exceeding ten minutes.

```markdown
## Device check
- Action: <one action>. | Observe: <one visible or measurable result>. | Minutes: <whole number>
```

The first command reads live issues after the sections have been posted. The second runs the
synthetic example offline.

```powershell
gh issue list --state open --json number,title,body --limit 1000 | py -3 scripts/device-checklist.py -
py -3 scripts/device-checklist.py scripts/fixtures/device-check-issues.json
```

The checked-in fixture is synthetic and disposable. Run retention steps only with synthetic test data. The
five steps correspond to the form fields. Steps 1–3 are the #11 retention checks; step 4 is a Mac setup
prerequisite and is excluded from the ten-minute budget; step 5 is the #21 timing check. If step 1 fails,
stop all later retention steps. Never use personal or health records. See the [install guide](../install-without-mac.md)
for the Sideloadly, backup, restore and HealthKit constraints.

## Ready to paste into #11

```markdown
## Device check
- Action: Open Settings > Backup, save synthetic data to Files outside the app, and verify the backup is readable. | Observe: Confirm the file is outside the app and readable; if not, mark Fail and STOP all further retention steps. | Minutes: 1
- Action: Renew over the existing copy with Sideloadly using the same Apple ID and bundle ID. | Observe: Confirm the seeded synthetic workout remains after renewal. | Minutes: 2
- Action: On the disposable synthetic install only, delete and reinstall, then use Settings > Backup > Restore backup… with the verified copy. | Observe: Confirm the seeded synthetic workout restores. | Minutes: 3
- Action: On a Mac, sign with a Personal Team and open Health access. | Observe: Confirm Health access works; if a Mac is unavailable, or Windows Sideloadly lacks HealthKit, mark Unsure / not run. | Minutes: 0
```

## Ready to paste into #21

```markdown
## Device check
- Action: During rest, edit and complete the next exercise's first set with one hand while the numeric keyboard is open. | Observe: Record elapsed time, taps, wrong turns and hesitations; confirm the value is retained and the intended set is marked complete. | Minutes: 4
```

Steps 1–3 and 5 total ten minutes; the Mac setup at step 4 is a prerequisite and excluded. Run the
fixture through the generator before posting issue sections. Its objects represent API issues with
`pull_request: null`.

## Reporting additional steps

The report form has fixed status and note controls for the prepared #11 and #21 steps. Use its **Additional checklist steps** field for any extra steps, one per line, in this format:

```text
Origin: #90 | Step: Find the latest recovery period | Status: Pass | Note: Completed without a wrong turn.
```

Use `Pass`, `Fail`, or `Unsure / not run` for each step. Include the originating issue on every line and keep notes free of personal and health records.

## Ready to paste into #90

```markdown
Use the real-device before/after procedure and observation fields in [#21](https://github.com/droidsam1/overreach/issues/21). Use the [repeatable checklist](https://github.com/droidsam1/overreach/blob/main/docs/design/device-checklist.md) for a short device check; record build and device configuration and omit personal or health records.
```
