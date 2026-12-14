# Road race benchmark dataset audit

Issue: [#706](https://github.com/droidsam1/overreach/issues/706) · Related specification: [#662](https://github.com/droidsam1/overreach/issues/662) · Audited 2026-12-14

## Decision

**Defer the age-aware recreational running reference bands in #660. No reviewed candidate qualifies for that claim.** Two versioned, CC BY 4.0 datasets allow redistribution of marathon results, but neither establishes a representative recreational-running population across the supported race distances. They can support a future, explicitly marathon-finisher comparison after the result timing basis, course eligibility, repeated-person handling, current-source version and cell uncertainty are resolved. They do not support 5K, 10K or half-marathon bands, or a label such as “recreational runner average.”

This is a research gate, not a finding that marathon comparisons can never be appropriate. If the product narrows to marathon finishers, the displayed group must say exactly which race editions and geography it describes and must remain descriptive. Do not extrapolate between distances or to all runners.

## Candidate audit

| Candidate and provenance | Permission and coverage | Measurement and selection | Decision |
| --- | --- | --- | --- |
| Albrecht, Ring-Jarvi & Hammerling, [Marathon Data 2000–2019](https://doi.org/10.5281/zenodo.6959864), Zenodo v1, published 2023-03-24; CSV 353.7 MB. Ten US races: Chicago, California International, Honolulu, Houston, Philadelphia, Marine Corps, Twin Cities, New York City, Los Angeles and Grandma’s. | Zenodo metadata declares CC BY 4.0. Dataset contains 3,343,216 rows in the downloaded v1 CSV. The provenance names races and years, but the file does not establish one common organizer-approved course/surface certification record or one uniform entry/qualifier rule. | Marathon finishers only; columns include sex, age, age group, “Gun Time”, and a numeric “Time”. The dataset does not document in-file whether every time is gun or chip/net time, nor enough timing-source detail to harmonize all editions. These ten US races are a selected set, not a probability sample of runners. No event has an explicit “recreational” participant label. | **Not eligible for the requested recreational or multi-distance bands.** Potentially suitable for a separately specified US marathon-finisher band after timing/source and course audits. |
| Burke, [London Marathon Data](https://doi.org/10.5281/zenodo.10960982), Zenodo v1, published 2024-04-11; workbook of five editions (2018, 2019, 2021, 2022, 2023; no 2020). | Zenodo metadata declares CC BY 4.0. Release description says elite runners and non-finishers are excluded. The workbook has 206,654 rows across five edition sheets. It includes age category, gender, country, bib number and finish-time fields. | London marathon finishers only, a single city and distance. Official result tables are named as source links, but the release does not specify a common chip/gun-time basis or a course certification audit. Bibs are edition-specific and there is no stable person identifier; repeated finishers across editions cannot be reliably identified from the release. | **Not eligible for the requested recreational or multi-distance bands.** Stronger fit for an explicitly London-edition marathon-finisher description, but not a general running reference. |
| Thuany et al. (2021), [Brazilian non-professional runner pace percentiles](https://doi.org/10.3390/healthcare9070829), *Healthcare* 9(7), 829. | The article is CC BY 4.0, but its data-availability statement says participant data are not public for ethical reasons. | 1,152 Brazilian runners, ages 18–72, from five regions; 5 km, 10 km, 21 km and 42 km; values came from an online questionnaire and self-reported running pace. The paper reports uneven age-category distribution and insufficient data to build charts separately for each distance. This is not a dataset of officially timed race finishes. | **Not eligible as a redistributable official-race-finish dataset.** The published article can be cited as evidence, but its tables/data cannot fill this issue’s source-data requirement. |
| Publicly assembled marathon-results GitHub projects, including [Andrew Miller’s collection](https://github.com/AndrewMillerOnline/marathon-results). | A repository-level MIT license exists, but the author says the records were gathered from original sites, are not guaranteed accurate, and are not cleaned. The license does not establish permission from underlying timing providers to republish copied records. | Coverage is mainly marathon; some races omit age or age group. Entry selection varies by race and year. | **Reject.** A permissive repository license alone does not clear provenance and underlying-data reuse rights. |

The audit used the Zenodo v1 records as they stood on 2026-12-14. The marathon CSV was downloaded from the record file endpoint and inspected locally; the London workbook was downloaded and its five sheets and fields inspected. No names, bibs or raw rows are committed to this repository.

## Cell and repeated-finisher audit

For a sensitivity check on the US release, I restricted records to M/F entries with numeric age at least 18, a numeric time, and the internally consistent age groups `18–34`, then five-year groups through `75–79`, and `80+`. The raw 3,343,216 rows reduce to 2,825,825 such rows; 517,391 rows are excluded for underage/missing or malformed age group, missing/invalid age, or missing/invalid time. This is a conservative data-quality filter, not evidence that the remaining records represent recreational runners.

Counts below are pooled finish records, not unique people. `Per-edition minimum` is the smallest count in any one race-year for that sex/age cell. The 95% column is the approximate binomial rank uncertainty around a median percentile, in percentile points (`±1.96 × 50 / √n`), under independent observations. It is only a nominal lower bound on uncertainty: repeated finishers and race/year clustering violate independence, so it must not be presented as a valid confidence interval for the target population.

| Sex | Age group | Pooled records | Per-edition minimum | Nominal median-rank 95% uncertainty | Status for a combined benchmark |
| --- | --- | ---: | ---: | ---: | --- |
| F | 18–34 | 535,702 | 15,373 | ±0.13 pp | Count ample; cohort/independence limits remain |
| F | 35–39 | 183,253 | 7,432 | ±0.23 pp | Count ample; cohort/independence limits remain |
| F | 40–44 | 166,703 | 5,595 | ±0.24 pp | Count ample; cohort/independence limits remain |
| F | 45–49 | 117,551 | 3,978 | ±0.29 pp | Count ample; cohort/independence limits remain |
| F | 50–54 | 77,086 | 2,623 | ±0.35 pp | Count ample; cohort/independence limits remain |
| F | 55–59 | 37,618 | 1,173 | ±0.51 pp | Count ample; cohort/independence limits remain |
| F | 60–64 | 16,574 | 429 | ±0.76 pp | Race-year cells vary; pool only with clustering analysis |
| F | 65–69 | 5,608 | 118 | ±1.31 pp | Sparse in some race-years; suppress race-specific values |
| F | 70–74 | 1,739 | 23 | ±2.35 pp | Sparse; suppress race-specific values |
| F | 75–79 | 391 | 2 | ±4.95 pp | Sparse; suppress |
| F | 80+ | 184 | 2 | ±7.23 pp | Sparse; suppress |
| M | 18–34 | 562,377 | 14,063 | ±0.13 pp | Count ample; cohort/independence limits remain |
| M | 35–39 | 274,215 | 8,808 | ±0.19 pp | Count ample; cohort/independence limits remain |
| M | 40–44 | 275,844 | 7,936 | ±0.19 pp | Count ample; cohort/independence limits remain |
| M | 45–49 | 219,255 | 6,564 | ±0.21 pp | Count ample; cohort/independence limits remain |
| M | 50–54 | 169,815 | 6,536 | ±0.24 pp | Count ample; cohort/independence limits remain |
| M | 55–59 | 97,141 | 4,022 | ±0.31 pp | Count ample; cohort/independence limits remain |
| M | 60–64 | 53,186 | 2,060 | ±0.43 pp | Count ample; cohort/independence limits remain |
| M | 65–69 | 20,985 | 706 | ±0.68 pp | Count varies; pool only with clustering analysis |
| M | 70–74 | 7,705 | 214 | ±1.12 pp | Sparse in some race-years; suppress race-specific values |
| M | 75–79 | 2,160 | 53 | ±2.11 pp | Sparse in some race-years; suppress race-specific values |
| M | 80+ | 733 | 16 | ±3.62 pp | Sparse in some race-years; suppress |

The raw US file contains 50,116 duplicate `(race, year, exact name)` rows overall; 38,622 fall within the adult filtered set. Exact-name overlap across race-years is large (423,580 distinct race/name pairs appear in more than one year), but this is not a unique-person estimate: common names collide, names vary, and the source has no stable participant ID. Thus finish counts cannot be interpreted as independent participants and repeated-finisher effects cannot be cleanly removed. The London release has the same unresolved repeated-finisher issue because bib numbers do not persist across years.

The age-group/sex table is an audit of candidate data, not an allowlist for #660. Even high-count cells inherit unknown duplicate-person dependence, selected event entry rules, mixed measurement detail, and no direct evidence of a recreational cohort. The nominal uncertainty intervals must not be used as if these limitations were solved.

## Geography, race and result eligibility

The only defensible geography labels from the two result datasets are “ten selected US marathons, 2000–2019” and “London Marathon editions 2018, 2019, 2021, 2022 and 2023.” Do not pool them into “global” or “recreational runners.” No race/year allowlist is approved for shipping in #660 by this audit.

If the work is reopened as a marathon-finisher benchmark, first require a versioned source with a documented timing field (chip/net or gun; never silently mix), official result provenance for every included edition, road-course and distance eligibility, race/year inclusion and exclusions, and stable de-identified linkage or an explicit repeated-finisher sensitivity analysis. Record qualifying standards or other entry cutoffs per race-year when known; otherwise state that the entry pathway is unknown and interpret results only as selected finishers. Report per-cell counts and uncertainty with race/year clustering, test sensitivity to omitting qualification/elite-selected events and individual races, and suppress cells whose support is not robust. The current data do not establish numerical minimum-cell thresholds, so this audit does not invent one.

Any eventual display must be optional, descriptive and labeled with population, geography, edition years, distance, timing basis and source version. It must not be coaching advice, a ranking or a judgment. A user may skip any age or category input; the app must not infer them. Personal progress remains available without those inputs. No non-marathon distance is eligible on evidence reviewed here.

## Sources checked

- [Albrecht et al., Marathon Data 2000–2019, Zenodo v1](https://doi.org/10.5281/zenodo.6959864), record and CC BY 4.0 metadata, accessed 2026-12-14.
- [Burke, London Marathon Data, Zenodo v1](https://doi.org/10.5281/zenodo.10960982), record, release description, workbook and CC BY 4.0 metadata, accessed 2026-12-14.
- [Thuany et al. (2021), DOI 10.3390/healthcare9070829](https://doi.org/10.3390/healthcare9070829), full text including methods, limitations, license and data availability, accessed 2026-12-14.
- [Andrew Miller’s marathon-results repository](https://github.com/AndrewMillerOnline/marathon-results), README and MIT license, accessed 2026-12-14.
- [ARRS](https://arrs.run/), checked as a possible source; its stated population is elite and sub-elite distance runners, not recreational finishers, and no redistributable license for its database was established in this audit.

## Outcome for #660

Keep #660 deferred. Reopen only when a source clears reuse permission and provenance, supports the intended recreational population and distances, provides comparable official timing and course metadata, and permits a reproducible cell audit including repeated finishers and clustered uncertainty. The two CC BY marathon datasets remain documented candidates for a future, narrowly labeled marathon-only study; they are not an approved source allowlist for the requested feature.
