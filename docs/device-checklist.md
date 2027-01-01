# iPhone device checklist

`python3 scripts/device-checklist.py` (Windows: `py -3`) turns the open issues that need an iPhone into one
numbered list of at most ten minutes. It reads issues opened by the repository owner.

## Section format

Add one section to the issue body, with one item per line:

```markdown
## Device check

- (2 min) Do: Open History. Check: Your last workout is listed.
```

- One action after `Do:` and one observation after `Check:`, in plain language.
- The minutes are a whole number. One issue's items add up to 10 at most.
- Items run in the order written and stay together. An issue that does not fit is listed for another session;
  print it with `--issue <number>`.
- The section ends at the next `#` or `##` heading or `---` rule. Code blocks and HTML comments that start a
  line are skipped; any other line inside it, or an item after the rule, is an error.
- Before a step that deletes data, add a step that confirms a backup outside the app.
- Observations must not ask for personal or health records.

## Workout technique cues

- Start a workout with a barbell squat, dumbbell curl and a custom lift.
- Enter reps, complete a set to start rest, and open the squat's technique cues.
  Check the timer continues and its controls work. Dismiss and confirm the reps remain.
- Repeat for the curl. Confirm the custom lift has no cue button.
- With VoiceOver enabled, check the button identifies its exercise, cues read in order,
  and dismissal returns focus to the originating button. With a keyboard connected,
  check focus and editing after dismissal. Repeat with large text.
