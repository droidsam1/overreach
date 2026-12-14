# Run matching policies

Garmin and Apple Health can expose separate records for one run. `RunDeduplication.resolve` finds candidate pairs and
applies saved user choices. A pair with competing overlaps stays unresolved until the athlete reviews it in History.

## Operation policy

| Operation | Policy | Unresolved pair | Confirmed link | Explicit separation |
|---|---|---|---|---|
| History and review | `history` | Keep and display every original; offer link, separate, or undo | Show one combined run | Show both originals |
| Recommendations and derived load/performance | `derivedContribution` | Exclude both candidate records from derived contribution | Use one combined run | Count both as distinct runs |
| Automatic dated plan completion | `planCompletion` | Exclude both candidate records | One combined run can complete at most one entry | Either recording can be considered independently |

This is deliberately conservative while the pairing is uncertain: neither source copy should create a duplicate
contribution or complete a plan entry without a clear link. Confirming or separating a pair updates the next resolution;
clearing the choice restores automatic matching. Original source records are never deleted or rewritten.

## Reproducible case

One 30-minute Garmin run overlaps two 20-minute Apple Health recordings. The Garmin record is the only one matching a
30-minute planned easy run, while the two Apple Health records do not fit its duration. Pair resolution is ambiguous
because either Apple Health record could be the Garmin copy. Before the policy was explicit, the History view kept all
three records and Recovery & Progress filtered the candidates, but Today sent all three to the plan matcher; that could
complete the dated entry from the Garmin record even though its source pairing was unresolved. Today also built the
shared analytical record using greedy deduplication. The named policies now keep all three visible in History and
exclude the candidate records from both derived contributions and automatic plan completion until reviewed.

The domain tests cover unresolved, linked, separated and cleared choices. The Today presentation test repeats the sync
and verifies that the ambiguous pair does not complete the plan entry. Device verification still requires Garmin and
Apple Health to be available, as tracked by [issue #40](https://github.com/droidsam1/overreach/issues/40).
