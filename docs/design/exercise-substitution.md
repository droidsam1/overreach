# Exercise substitutions in an active workout

Use this design for [#556](https://github.com/droidsam1/overreach/issues/556).

## Evidence and limits

- **Specific strength.** ACSM emphasizes specificity and heavier loads for maximal strength. Haugen et al.
  pooled 13 studies (1,016 adults). Strength gains favored training in the tested modality. The five
  hypertrophy studies found no clear average difference between machines and free weights. Pooled results
  cannot establish equivalence for a particular exercise pair or muscle region.
  [ACSM 2026](https://doi.org/10.1249/MSS.0000000000003897) ·
  [Haugen et al. 2023](https://doi.org/10.1186/s13102-023-00713-4)
- **Local stimulus.** Eight exercise-variation studies in 241 young men suggest exercise selection can
  change regional growth. Review primary and secondary muscles, joint actions, direction, range and region
  emphasized, resistance profile, stability and likely limiting muscle. Shared muscle tags and acute EMG
  cannot establish the same long-term stimulus. [Kassiano et al. 2022](https://pubmed.ncbi.nlm.nih.gov/35438660/)
- **Bench press and push-ups.** Kikuchi and Nakazato adjusted push-up position to match a light bench
  condition near 40% of bench 1RM in 18 young men over eight weeks and observed comparable chest and
  triceps growth. Calatayud et al. found similar short-term strength gains with band-resisted push-ups
  and bench press when trained at their own 6RM. These results depend on the tested setup. Hand support
  changes across push-up positions, and matched external resistance has yielded different repetition
  capacities. A percentage of body mass at the hands cannot serve as a bench-to-push-up load conversion.
  [Kikuchi and Nakazato 2017](https://pmc.ncbi.nlm.nih.gov/articles/PMC5812864/) ·
  [Calatayud et al. 2015](https://doi.org/10.1519/JSC.0000000000000589) ·
  [Suprak et al. 2011](https://pubmed.ncbi.nlm.nih.gov/20179649/) ·
  [Alizadeh et al. 2020](https://pmc.ncbi.nlm.nih.gov/articles/PMC7196742/)
- **Effort calibration.** Meta-regressions relate closer proximity to failure to hypertrophy, with
  uncertainty about the exact dose. Lifters' estimates of reps in reserve also have substantial error.
  Use reps and effort to guide an editable first set. Matching effort alone cannot establish equal
  stimulus or reproduce specific strength and power work.
  [Robinson et al. 2024](https://pubmed.ncbi.nlm.nih.gov/38970765/) ·
  [Halperin et al. 2022](https://pubmed.ncbi.nlm.nih.gov/34542869/)

## Picker

Show the original and the confirmed purpose of the slot, based on the prescription and explicit
lift-specific goals. With unknown intent, describe muscular overlap and leave goal preservation unconfirmed.

| Section | Eligibility | Row explanation |
| --- | --- | --- |
| **Keeps today's goal** | Reviewed substitution for this purpose with a feasible rep and effort prescription | Muscles and intent retained, plus important differences |
| **Variations** | Related pattern with changed emphasis, specificity, dose constraints or uncertain goal match | What it shares and what changes |
| **All other exercises** | Searchable catalogue | Known muscles and equipment |

Start with reviewed directional pairs for horizontal push and rows. Catalogue muscles and movement
patterns can surface candidates for review. Name matching, muscle tags and shared equipment alone cannot
assign the top tier. Unknown custom exercises stay searchable. Omit empty sections, keep section order
during search and show each candidate once. Put one reason on each suggested row and details in its preview.

Floor push-ups can keep a chest hypertrophy goal when a suitable difficulty can be achieved. For a barbell
bench strength slot, put them in **Variations** with “Trains chest and triceps. Changes the barbell strength
goal.” Surface infeasible dose before applying. Treat power, tempo and technique prescriptions as specific
unless the reviewed match preserves the relevant constraint.

## Starting prescription

- Use the substitute's recent comparable sets, including reps and logged effort when available, and its own
  load and progression rules. Show the basis in the preview. Respect per-dumbbell weight, machine increments,
  assistance and bodyweight conventions.
- With sparse history, prompt for a conservative first-set load or variation and editable rep and effort
  guidance. Let the athlete adjust after the set. Offer supported bodyweight regressions, progressions,
  assistance or added load. Never copy or convert the original load, tonnage or estimated 1RM.
- Carry the remaining working-set count and keep the rep and effort intent where feasible. Preview changes
  and require confirmation when the prescription cannot be preserved. Evaluate the substitute against its
  own effective target. Retire original pending sets without recording a target miss.
- Keep logged sets on the original. Replace an untouched row in place or insert the substitute next after
  logged work. Cancel restores the load sheet and its input. Persist through draft resume and history.

Verify both bench goals, a row that changes emphasis, an unmapped custom exercise, substitutions with and
without history, and partially logged work. Check all three app languages, large text and VoiceOver.

## Reviewed movement descriptors

`ExerciseCatalog.reviewedMovement(for:)` supplies qualitative descriptions for six standard
executions. They are catalog metadata, never stored with a user's exercises. Changed names,
muscle mappings, equipment or patterns and custom records receive no descriptor. An absent
region means regional emphasis is unknown. Actual range, technique and resistance depend on
the athlete and setup; the range and loading categories describe the usual setup only.

| Basis key | Basis and limits |
| --- | --- |
| squat-biomechanics | [Squat biomechanics review](https://pmc.ncbi.nlm.nih.gov/articles/PMC10987311/) describes hip and knee demands and the effect of depth and trunk position. |
| lifting-biomechanics | [Sticking point review](https://doi.org/10.1007/s40279-016-0615-9) discusses joint leverage in bench press and deadlift. The Romanian deadlift entry describes the hip-hinge variant qualitatively; its phase-specific loading is not measured here. |
| joint-actions | [Biomechanical principles](https://clinicalgate.com/2015/03/18/biomechanical-principles/) explains joint torque and the changing moment arm in a curl. Row and pushdown actions describe conventional cable execution; cable direction and support vary with setup. |

These descriptions cannot establish regional hypertrophy, equivalence between exercises or a
fatigue ranking. Substitution decisions and user-facing explanations remain separate work.

Loading categories describe how external moments change across a repetition. Squat demand
varies with depth and trunk angle. Hinge and press demands vary with the load's moment arm
relative to the joints. In a standing dumbbell curl the external elbow moment is largest
near a horizontal forearm under gravity. Cable row and pushdown demand varies with the
cable line relative to the joint across the arc; the setup is needed to locate a peak.
These descriptions do not quantify muscle force or establish a fatigue ranking.

## Directional reviews beyond horizontal push

These are programming examples for [#1034](https://github.com/droidsam1/overreach/issues/1034).
They describe usual executions of the named built-ins, with a confirmed goal and a feasible
setup. The six [reviewed descriptors](#reviewed-movement-descriptors) provide a starting point.
The alternatives below do not acquire runtime descriptors or an automatic top-tier match from
this document. Their regional effects and exact resistance profiles depend on execution.
Confidence refers to the conditional programming judgment, not a measured equivalence.

| Direction and goal | When to show a variation | When the stimulus is defensible | Differences and when to abstain |
| --- | --- | --- | --- |
| Squat (Barbell) → Leg Press, quadriceps growth | A leg press is available and the athlete can use a controlled, comfortable knee and hip range. | A challenging, feasible rep and effort dose can train the knee extensors. Confidence moderate for the broad goal. | Back support and platform geometry change trunk demand and hip/knee moments. Depth and foot position change emphasis. Regional growth is unconfirmed. Abstain from preserving squat skill, balance or barbell strength. |
| Romanian Deadlift (Barbell) → Romanian Deadlift (Dumbbell), hamstring growth | Dumbbells permit a controlled hinge and sufficient load and range without grip ending the set early. | Hip extension with a modest knee bend can load the hamstrings through the hinge. Confidence moderate for the broad goal, low for regional equivalence. | Dumbbell placement and available loads may limit range and resistance. Grip can limit work. Abstain if available weights are too light for the intended dose or the goal is barbell hinge performance. |
| Seated Row (Cable) → Incline Row (Dumbbell), upper-back growth | An incline bench and dumbbells allow chest support and a repeatable pull toward the torso. | A controlled row with appropriate elbow path and effort can train the upper back. Confidence limited for the broad goal. | Chest support changes stability; gravity changes the external moment across the arc compared with the cable line. Elbow path can shift lat and rear-delt contribution. Abstain when the bench blocks the desired range or a specific cable strength test is intended. |
| Bicep Curl (Dumbbell) → Incline Curl (Dumbbell), elbow-flexor growth | A stable incline bench allows the upper arm to sit behind the torso without discomfort. | Challenging elbow flexion with controlled range can train the elbow flexors. Confidence moderate for the broad goal, low for matching regional growth. | Shoulder position changes biceps length and the dumbbell moment across the arc. Regional response can differ with curl selection. Abstain from promising a particular region or when the intended shoulder position cannot be used. |

For every pair, an unknown goal, changed catalogue identity, unavailable setup or infeasible dose
leaves goal preservation unconfirmed. Show a related variation only when its shared action and
important differences can be explained. Use the substitute's own comparable history or ask for an
editable conservative first set. Never infer a load ratio or copy tonnage or estimated 1RM.

### Reversed direction and specificity

Leg Press → Squat (Barbell) requires a rack, suitable setup and confidence under the bar.
For a general quadriceps goal it may be a variation when the dose is feasible. A machine-only
session or a set limited by trunk control cannot establish the intended quadriceps dose.
The forward direction's feasibility does not approve the reverse direction.

For a heavy barbell squat strength test, a leg press can provide leg work while omitting the
specific barbell task. Even equal reps and reported effort cannot verify the strength goal.
Show the leg press as a variation if useful and explain the lost specificity. Abstain from a
strength-preserving recommendation or a converted barbell target.

### Evidence and uncertainty

The [ACSM position stand](https://doi.org/10.1249/MSS.0000000000003897) supports specificity
for maximal strength. [Haugen et al.](https://doi.org/10.1186/s13102-023-00713-4) found
modality-specific strength gains and no clear average hypertrophy difference across modalities.
These results do not validate any pair here. The [gluteus maximus review](https://doi.org/10.3389/fphys.2025.1542334)
supports growth with several exercises and notes range and setup variation. The
[RDL versus Nordic trial](https://pubmed.ncbi.nlm.nih.gov/40085810/) informs uncertainty about
hamstring architecture and cannot establish dumbbell versus barbell equivalence.
The [curl trial](https://pubmed.ncbi.nlm.nih.gov/39809454/) compared preacher and incline
curls and found a proximal thickness difference and strength specificity. Its comparison
cannot quantify the standing-to-incline change. Row guidance relies on joint actions and
setup mechanics, with no direct regional-growth comparison established here.
The [exercise-variation review](https://pubmed.ncbi.nlm.nih.gov/35438660/) supports caution
about regional effects. Pair-level guidance remains conditional and requires future validation.
Device interaction and accessibility verification remain with [#556](https://github.com/droidsam1/overreach/issues/556).
