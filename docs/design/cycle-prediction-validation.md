# Cycle prediction: replay results and next validation

Record of the replay of next-period predictions (ADR-0078, update; harness from #1137 in
`Packages/OverreachCore/Tests/AnalyticsTests/CyclePrediction*`), run up to 2027-01-01. Everything under
[Next steps](#next-steps-proposals) is a proposal; none of it is decided.

## Where it stands

- The elapsed-day update has a lower CRPS than the baseline on every synthetic cohort and on the Creighton corpus.
- It does **not** pass on Creighton: day-0 coverage is 0.939 (0.929 with all lengths as real), above ADR-0078's
  77–86 % band. The range is wider than needed there.
- The elapsed-day model has the same day-0 distribution as the baseline, so under the current ADR it cannot pass
  where the baseline's coverage is outside the band.
- The owner's decision is pending. #1164 stays open and nothing ships.
- The app shows the S5 range. The coverage measured here is of the 10th–90th percentile of the S6 distribution,
  not of the S5 range.

## Method

Walk-forward per woman: each cycle is forecast from the earlier ones, on day 0 and, while no period has started, days
14, 28 and 35. Scored cycles follow `NextPeriodPrediction.score`. CRPS is averaged per woman; day-0 coverage and
median absolute error are pooled over scored cycles. The 95 % interval of the CRPS difference is a bootstrap by woman
(2,000 resamples, fixed seed). The three pass criteria are in ADR-0078.

## Synthetic cohorts

These check the code; they are not evidence about real people.

| Cohort | CRPS baseline | CRPS elapsed-day | Difference, 95 % | Day-0 coverage |
| --- | --- | --- | --- | --- |
| matched (2,000 women) | 2.658 | 2.372 | -0.286 [-0.296, -0.276] | 0.860 |
| regular | 1.228 | 1.211 | -0.017 [-0.027, -0.008] | 0.997 |
| irregular | 3.909 | 3.432 | -0.476 [-0.523, -0.430] | 0.767 |
| long cycles | 2.144 | 2.006 | -0.138 [-0.163, -0.115] | 0.939 |
| missed logs | 1.784 | 1.733 | -0.051 [-0.064, -0.038] | 0.967 |
| mixed ages | 2.484 | 2.243 | -0.241 [-0.285, -0.200] | 0.909 |

Matched data sit on the upper bound (0.850–0.869 across seeds at 200 women) and irregular data just under the lower
one (0.758–0.775), so pass or fail there is chance.

## Creighton corpus

Najmabadi and Stanford, "Menstrual Cycles Length of Women in the USA and Canada, 1990-2013", The Hive, University of
Utah, doi [10.7278/rgp0q-5p086](https://doi.org/10.7278/rgp0q-5p086) (version 1:
`10.7278/S50d-4gxs-s4hj`), CC BY-NC 3.0, file `CrMcyclelength_share.csv`. The data and the converted corpus are
not committed, and no constant was fitted to them.

| | Main | Sensitivity |
| --- | --- | --- |
| Long cycles that S5 flags | neither scored nor used | treated as real cycles |
| Women / scored cycles | 471 / 2,543 | 475 / 2,582 |
| CRPS baseline → elapsed-day | 2.465 → 2.360 | 2.937 → 2.816 |
| Difference, 95 % | -0.105 [-0.131, -0.080] | -0.120 [-0.156, -0.090] |
| Day-0 coverage | 0.939 | 0.929 |
| Day-0 MAE (median of last 6) | 2.631 (2.644) | 3.071 (3.065) |
| Verdict | does not beat (coverage) | does not beat (coverage) |

### Preparation

The file has 3,324 rows from 581 women. One line per woman went into the replay's corpus format
(`CyclePredictionCorpus`: `age: length,length,…`):

1. Group by `new_id` and sort by `cycle_number`; take the age of the first row. Write women in numeric `new_id`
   order: it affects the seeded bootstrap.
2. Keep every `cycle_length`, including the 7 rows whose `conception_cycle` is `Missing`. Drop the 180 rows with a
   blank length, all of them conception cycles.
3. Drop the 19 women left without a length.

That gives 562 women and 3,144 lengths (15–98 days, ages 18–40); 87 women have one length and nothing to score.

The sensitivity run used a temporary copy of the tests in which `CyclePredictionReplay.Woman` sets
`answer: .realCycle` instead of `nil`; the corpus format cannot mark it.

### Repeat it

Save the corpus outside the repository. `scripts/test-core.sh` does not forward the variable, so from the repository
root in Git Bash (drop `MSYS_NO_PATHCONV` and `cygpath` elsewhere):

```bash
MSYS_NO_PATHCONV=1 docker run --rm \
  -v "$(cygpath -m "$PWD"):/src" -v overreach-swift-build:/build \
  -v "C:/<folder>/corpus.txt:/corpus.txt:ro" -e CYCLE_REPLAY_CORPUS=/corpus.txt \
  -w /src swift:6.0 swift test --package-path Packages/OverreachCore --scratch-path /build \
  --filter CyclePredictionReplay
```

## Limits

- Selected population: regular bleeding and followed for up to a year. The readme's methods say no known
  subfertility, yet one source cohort (CMFS) included presumably subfertile women. It says nothing about
  athletes or irregular cycles.
- 170 pairs of consecutive lengths skip a `cycle_number` and were joined as consecutive cycles.
- 397 of the 562 women start above `cycle_number` 1, so their first cycle here is not their first observed one.
- Aggregate results have now been seen. A split of this corpus is no longer a blind test of a change they inspired.

## What it implies

- **#1164** (show the elapsed-day range): its condition is not met.
- **#1159** (full model): it must pass the same three criteria. Its CI cohorts propose a 0.77–0.87 band, which differs
  from ADR-0078's 0.77–0.86; settle that before running it. Its plan to tune on half of Creighton needs a second,
  unseen dataset for the decision.
- **ADR-0078** takes the decision on Creighton and fits no constant to it. Deciding on another dataset, fractional
  quantiles or #1159's tune-on-half plan each need an update to it first.

## Next steps (proposals)

1. Get a second dataset, Marquette first (below). Check its size, population and overlap before relying on it.
2. Before any run on it, commit a pre-registration: constants and their sources, comparison arms, pass criteria,
   preparation rules and both long-cycle treatments. Change nothing after seeing the result; a new idea needs new data.
3. Any new width or criterion chosen after seeing Creighton is validated only that way.
4. Keep the app as it is until then. Logged cycles stay on the device; the cycle screen's "Within the estimated
   range" count is the athlete's own check. It does not show the prediction error that ADR-0078 mentions.

### Tests to run

| Test | Question |
| --- | --- |
| Day-0 calibration: narrower age prior; interpolated (fractional) quantiles instead of whole days | Does coverage reach the band without a worse CRPS? The ends of a whole-day range both count. |
| Range width in days, next to coverage | Is a passing range also narrower and so more useful? |
| Coverage of the S5 range itself | How wide is what the app shows today? |
| Coverage by age, by spread of the earlier cycles and by number of earlier cycles | Who gets a range that is too wide or too narrow? |
| Long cycles both as flagged and as real | Does the verdict depend on the choice? |
| Split a woman at `cycle_number` gaps instead of joining | Do joined gaps change the result? |
| Irregular and athlete populations | Does anything transfer to the intended users? |
| #1159 full model against whichever simpler model would ship | Is the extra complexity worth it? |

## Candidate datasets

Checked 2027-01-01 from the linked page or paper unless noted. None was downloaded and nobody was contacted.

| Source | Size and population | Access and licence | For us |
| --- | --- | --- | --- |
| [Marquette, Fehring 2012](https://epublications.marquette.edu/data_nfp/7) | Participants in a trial of two natural family planning methods; the record states no counts. Cycle number and length, demographics, health history, mucus and fertile-day fields | Open download (SPSS and CSV), CC BY-NC-ND 4.0: non-commercial, share no derived file | Best next candidate |
| [mcPHASES 1.0.1](https://physionet.org/content/mcphases/1.0.1/), doi 10.13026/ccxq-br61 | 42 young adults in Canada, up to two 3-month intervals; daily LH and oestrogen and progesterone metabolites, symptoms, wearable data | PhysioNet credentialing, CITI training and a data use agreement; scientific research only. No stated rule for applicants without an institution (not verified) | Too few cycles for length; possible for LH or temperature rules |
| [Apple Women's Health Study](https://doi.org/10.1038/s41746-023-00848-1) | 12,608 participants, 165,668 cycles in the 2023 analysis; US iPhone users | Aggregated de-identified data on request to the corresponding author, reviewed against consent and protocol | Its data statement does not mention per-woman sequences |
| [Clue](https://doi.org/10.1038/s41746-020-0269-8) | 378,694 users, 4,881,697 cycles, ages 21–33 | Not shared directly; ask Clue by BioWink and sign a data use agreement. Whether an individual can is not verified | Large and relevant; needs the company |
| [Natural Cycles](https://doi.org/10.1038/s41746-019-0152-7) | 124,648 users, 612,613 ovulatory cycles | On reasonable request, with the company's permission | Needs the company; only ovulatory cycles |
| [FitrWoman athletes](https://doi.org/10.1038/s41598-021-95960-1) | 2,125 female athletes, 16,524 cycles | Licensed from Orreco; not freely available | Closest population; no route offered |
| [Polish athlete survey](https://zenodo.org/records/23186785) | 309 professional athletes, one questionnaire | Open download (SPSS), CC BY 4.0 | Cycle lengths not listed (not verified); no prediction sequences expected |
| [BioCycle](https://www.nichd.nih.gov/about/org/dir/dph/officebranch/eb/biocycle) and other [NICHD DASH](https://dash.nichd.nih.gov/Resource/FAQs) studies | BioCycle: 259 women, 18–44, two cycles each | Requester must be senior permanent staff of an institution, with its signing official | Not obtainable by an individual |
| [SWAN](https://agingresearchbiobank.nia.nih.gov/studies/swan/details) | 3,302 midlife women; a subset kept menstrual calendars | Request through the NIA biobank, non-commercial, within SWAN's aims; who may apply and whether public ICPSR files hold the calendars are not verified | Midlife: the app gives no range from 50 |
| Tremin, [BIMORA subset (ICPSR 4452)](https://doi.org/10.3886/ICPSR04452.v2) | Calendar cards of Tremin women; 156 in BIMORA (search result; the page refused the fetch) | Public and restricted files, the latter under a restricted data use agreement (search result) | Midlife; no current route to the full Tremin calendars found |

Other DASH studies were not surveyed one by one. Kaggle cycle files turned up by search are synthetic or of unknown origin; do not use them for a decision.
Non-commercial licences suit a local replay; whether such data may inform shipped constants is an open legal question
(#1159).
