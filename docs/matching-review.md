# Review of `src/matching/` (FRS ↔ LCF, WAS, SHS matching)

Claude, 4 Dec 2026. I read `MatchingLibs.jl` and `matching/{Common,Model,LCF,WAS,SHS}.jl`, and skimmed `old_code.jl`, which isn't included anywhere. I also checked several points against the raw LCF files in `/mnt/data/lcf` and the `dictionaries` schema. Nothing has been changed.

## How it works (my reading)

- **Scoring:** each FRS household is scored against every donor record (`model_row_match` in each dataset's module). The score is the sum over variables of a 3-level match score: 1 for an exact category, 0.5 for the coarser grouping, and 0.1 for the coarsest. LCF and WAS also get a region bonus that favours Scotland (`region_score_scotland`).
- **Shortlist:** `match_recip_row` keeps the 20 best scores and re-sorts those 20 by income closeness.
- **Default donor:**
  - LCF and WAS: the first of the 20 (`default_hhld = hhid_1`).
  - SHS: chosen at random among the 20, with probability ∝ (LA households / LA sample count) × score. This is how council areas get their right shares.

The approach is sound: a standard hot-deck / statistical matching on shared characteristics, with income as a tie-breaker. The variable mappings are mostly careful, and the comments record real data problems. My main concerns are with how **missing data**, **ties** and **donor weights** are handled, because these can bias which donors get chosen. There are also some mapping bugs and dead code.

## Checked and fine

- **LCF marital status:** `a006p` uses the same codes in every year from 2018 to 2022 (counted among reference persons: 1, 3–8). `recode_marital` handles these correctly. The 2022 labels in `dictionaries` are wrong (they show a shifted coding), and so is the a006p docstring at LCF.jl:297; the data isn't.
- **LCF reference-person alignment:** `lcfhh.a006p = hrp_only.a006p` etc. (LCF.jl:540, 588–589) copy by position. I checked: after the `innerjoin` the reference-person rows come out in exactly household order (26,403 = 26,403, same case and year). The raw and derived person files also line up on case *and* person. So it's correct now, but it relies on `innerjoin`'s row order, which DataFrames calls undefined. Use `leftjoin(lcfhh, hrp_only; on=[:case,:datayear])` or `order=:left` so it can't silently break.
- **`a094`** (socio-economic class) is never 0, so `Common.map_socio`'s `@argcheck 1:12` doesn't fire.

## 1. Biases in who gets chosen (most important)

**1a. Missing variables penalise whole years.** When a donor variable is missing, the code returns `rand(Int, …)`, which never matches, so the donor scores 0 on that variable while donors with it present can score up to 1. LCF accommodation type (`a116`) is **blank for every household in 2020, 2021 and 2022**: I checked, and 0 of 15,492 rows are filled in. So 2018/19 donors get up to a 1-point advantage over 2020–22 donors. When scores are this close, that will heavily over-select 2018–19 LCF donors.

- WAS waves 1–2 have a similar but worse problem: `any_wages`, `any_selfemp` and `any_pension_income` are set to **0** (not missing), and income to 0. Those donors look like households with no wages, self-employment or pensions. They then wrongly match FRS households with none, and look wrong for everyone else.
- **Fix:** treat a missing donor variable as *neutral*. Either skip it and rescale the score (score/possible), or give it the average score that variable gets. Or drop variables that are missing in most of the pool (a116 is missing in 3 of 5 years). Exclude WAS waves 1–2 if they're in the pool.

**1b. Ties are broken by file order.** With a dozen or so categorical variables, many donors share the top score. `sort(…; lt=islessscore, rev=true)[1:20]` is a stable sort, so ties keep **file order**: earliest year, lowest case number. Only then does income re-sort those 20. So among equally good donors, early-year, low-numbered cases are systematically preferred, and income never gets a say beyond the first 20.

- **Fix:** sort on (score, income closeness) together, or put income closeness into the score as a small continuous term. At least break ties randomly with a fixed seed.

**1c. Donor survey weights are ignored.** WAS deliberately **oversamples wealthy addresses**, so among equally good matches, wealthy donors are over-represented relative to the population. Picking the top match (or the first in file order) carries that over into the FRS, which should push imputed wealth up. LCF weights matter less, but the same point applies.

- **Fix:** choose the default donor from the top-k with probability ∝ donor weight (× score), as the SHS code already does with LA sampling fractions. Check by comparing weighted wealth distributions: WAS Scotland vs. FRS after matching.

**1d. WAS is a panel.** The same household appears in several waves, so the top 20 can be the same household several times, which reduces diversity. `fill_all_waves_ids!` builds a cross-wave id but nothing uses it for de-duplication. Use one wave per household (the latest) or de-duplicate on `all_waves_id`.

**1e. Reproducibility.**
- SHS's `wsample` has no seed, so every rebuild gives different LA assignments.
- `Definitions.scodefind` fills the 66 SHS cases missing a council area with a random council area.
- Missing FRS dwelling type gets a random real category in `model_to_shs_map_accom`.

Seed an explicit RNG, e.g. `MersenneTwister(…)`, and pass it through.

**1f. Donor reuse.** It's worth measuring how often each donor is used (`countmap(matches.hhid_1)`). A few donors standing in for hundreds of FRS households is a sign the scoring is too coarse.

## 2. Mapping bugs

| Where | Problem | Effect |
|---|---|---|
| SHS.jl:559 `map_composition` | SHS `hhtype_new == 8` (single pensioner) is mapped to "other" (4,3) | FRS single pensioners (`single_person` → 1,1) never match SHS single pensioners on composition, and FRS pensioner couples (4,3) do match them. Should be `1,1`. |
| WAS.jl:54 vs :73 | WAS lone parent → (2,**2**), but FRS `single_parent` → (2,**1**) | Level 2 inconsistent: FRS lone parents get a partial match with single people instead of with couples with children. |
| WAS.jl:133 `model_was_map_socio` | FRS lower managerial (5) and higher supervisory (6) → NS-SEC 3 (intermediate); lower technical (11) → 6 (semi-routine); students (15) → 8 (never worked) | In standard NS-SEC these belong to classes 2, 2, 5 and "not classified". Please check against the FRS NS-SEC codebook: the enum names in Definitions look shortened. |
| LCF.jl:50 `recode_frs_socio` | Higher supervisory → 1 (large employers / higher managerial) | Standard NS-SEC puts it in class 2 (LCF code 3). Same caveat. |
| LCF.jl:783–785 | `cc1317t` is used for both `trade_union_subs` and `nappies` (×0.5) | Categories double-count baby goods (1.5×) and reduce `other_misc_goods` to match. Totals still add up, so the check at LCF.jl:805 can't catch it, but VAT categories are wrong. |
| LCF.jl:741 vs :758 | `cc6212t` is in both `postage` and `insurance` | Same pattern: `other_recreation` is reduced by a misc-section item. |
| Model.jl:302/308 `composition_map` | Pensioners are 66+ for men and 65+ for women | Probably meant to be State Pension age for both. |
| LCF.jl:658 | Comment asks whether children's sweets are double-counted in `hot_and_eat_out_food` | Still open. |

## 3. Code that would fail if run

- **`MatchingLibs.create_was_matches`** calls `was.create_subset()` with no arguments, but `WAS.create_subset(was, wave)` needs two. So `scripts/create_full_artifacts_set.jl` stops at the WAS step (line 81). The current WAS artifact must have been made another way, e.g. `scripts/was-hacks.jl`. That should be written down, or the driver fixed (`stack_wass()` + the wave selection).
- **Dead functions that would error:**
  - `MatchingLibs.map_example` (calls `map_recip_row`, which doesn't exist);
  - `Common.age_grp` (`frs_age_map`) and `Common.age_map` (`hhagegr4`, `agein`);
  - `Common.create_was_frs_matching_dataset` and `checkall` (`CHECKING_VARS_LENS` vs `CHECKING_VAR_LENS`, plus about 10 undefined functions);
  - `Model.age_hrp` (`hh`, `Common.age_hrp`);
  - `Model.map_accom` (calls the one-argument `Common.map_accom` with two);
  - `Model.map_socio` (FRS codes go up to 17, but `@argcheck 1:12`);
  - `WAS.map_socio(::Real)` (two-argument call) and `WAS.regionmap` (`frs_regionmap`);
  - `SHS.model_row_shs_match` (returns `nothing`).

  Delete them, or move them to `old_code.jl`.
- **Latent errors on missing values:**
  - `Common.map_tenure` and `Common.map_accom` run `@argcheck` *before* their `ismissing`/string checks, so those branches can never run, and a `missing` value raises an error.
  - `Model.map_tenure` returns a length-2 vector for missing tenure, but `Common.map_tenure` returns length 3, so `score`'s length `@argcheck` would fail.

## 4. Smaller points

- **Missing values are handled four different ways:** `rand(Int, …)` (never matches), zeros (`Common.map_region`, `SHS.map_accom`: two missings then *match* each other), a random real category (SHS dwelling), or an assert. Choose one convention, ideally "neutral" (see 1a).
- **`Common.score(::Int,::Int)`:** the docstring says "within 2 steps" but the code tests `abs(a-b) < 2`, i.e. 1 step.
- **Income:**
  - `compare_income` scales every dataset by the LCF top-code (2420.03). LCF `p344p` is top-coded but the FRS gross income isn't, so all high-income FRS households look equally far from top-coded donors.
  - The WAS income is `dvtotgir/52` uprated by nominal GDP. Check it's the same concept and price date as `hh.original_gross_income`.
  - SHS has `tothinc` (net income), but it isn't used at all, not even as a tie-break.
- **Region bonus:** `region_score_scotland` scores only the donor's region, not the FRS household's. That's fine while the FRS sample is Scotland-only, but wrong for any rUK run.
- **Performance:** the per-person loop in `load5lcfs` (LCF.jl:554) scans all households for every person (about 60k × 26k comparisons). A `groupby` / `combine` would take seconds. `hack_income_field_to_sample_freqs` does a similar full scan per lookup.
- **Docstrings:**
  - `recode_marital` describes raw `a006`, but it's fed `a006p` (which happens to use the same codes).
  - `create_subset` sets both `a006` and `a006p` to `a006p`.
  - The comment at LCF.jl:626 says `a006` comes "from raw dataset", which it doesn't.

## Suggested order

1. Fix the two composition mappings and check the NS-SEC mappings: small and clear.
2. Make missing values neutral and deal with the WAS waves 1–2 zeros (1a).
3. Tie-breaking plus weighted, seeded donor choice (1b, 1c, 1e). Then re-run the matches and compare before and after:
   - donor-year shares;
   - donor reuse;
   - weighted wealth and spending distributions against WAS and LCF Scotland.
4. Fix `create_was_matches` so all three artifacts can be rebuilt with one script. Delete the dead code.
5. Add a small test per dataset: every `map_*` pair returns vectors of equal length over all codes present in the data. That would have caught most of section 3.

---

# Adding the new survey years (scan, 4 Dec 2026)

I compared the newest files on disk with the years the code reads. I used the files themselves (headers, value counts) and the `dictionaries` schema (variable lists and codes, 2023 vs 2024 FRS, 2022 vs 2023 SHS).

| Survey | Code reads now | Newest on disk | Verdict |
|---|---|---|---|
| FRS | build 2015–2023; model sample `[2019,2021,2022,2023]` | 2024/25 (`/mnt/data/frs/2024`) | Ready to add. No code changes needed. |
| LCF | 2018–2022 (`load5lcfs`, hard-coded) | 2023 (`2324`), 2024 (`2425`) | Same structure; file names change. Add both. |
| SHS | 2019–2022 (`create_shs(2019:2022)`) | 2023 (`2324`) | Same structure and codes. Add it. |
| WAS | waves 1–5 + rounds 6–8 | round 8 (already in `WAS_WAVE_HH/PERS`) | **Nothing newer on disk.** Round 9 isn't there; `dictionaries` has WAS metadata only to wave 7, not round 8. |

## FRS 2024/25

- **Variables:** every variable the creation code reads (`HouseholdMappingFRS_Only.jl`, `frs_hbai_creation_libs.jl`, the `frs2425` combined file's JSA/ESA types and mortgage fields) exists in 2024/25.
- **Code lists:** no code list changed between 2023/24 and 2024/25 for any variable present in both years, including the BENEFITS benefit codes.
- **Already handled:**
  - `INTDATE` changed from "m/d/yyyy" text to days since 1960 (`parse_frs_date`);
  - the combined file is now `frs2425.tab`, which `create_data` names from the year;
  - Incomes.jl already covers the FRS benefit codes up to 2024/25.
- **Dropped in 2024/25, none used by the model:**
  - the `month` variable in every table (a new `v1` appears);
  - most council-tax detail in `househol` (`ctamt`, `ctannual`, `ctdisc`, …; `ctband` and `ctrebamt` remain);
  - the **whole material-deprivation block in `benunit`** (178 variables: `addhol`, `cdep*`, `oa*`, `mdhh*`, …).

  If you ever want material-deprivation outputs, 2024/25 can't provide them.
- **Renamed:** `mntnprs1–9` → `mntnpr01–15` (maintenance), not used.
- **Supporting data is already there:** `indexes.tab` runs to 2030 and `historic_benefits.csv` has 2024 and 2025 rates.
- **Hard-coded years to change:**
  - `scripts/create_full_artifacts_set.jl`: `DATA_YEARS = [2019,2021,2022,2023]` → probably `[2021,2022,2023,2024]` (a 4-year window), or keep 2019. Also `SCOTBEN_DATA_VERSION`.
  - The same script's disability-regression input names (`model_households-2015-2023-…`).
  - The example arguments in `create_frs_subsets.jl` / `create_data_to.jl` (`2015 2023` → `2015 2024`).
  - `scripts/hbai-scotben-compares.jl` (2023 only). There's no HBAI 2024/25 on disk (`/mnt/data/hbai/2024-ed` runs to 2023/24), so validating 2024/25 against HBAI waits for that.
- **After rebuilding:**
  - rerun the 2027 weighting: the sample changes, so check the chi-square convergence (the disability row 49 problem may move);
  - regenerate LA weights, wage relativities, disability regressions and legal-aid probabilities, as the script already does.

## LCF 2023 and 2024

- **Variables:** all 175 LCF variables used in `matching/LCF.jl` (matching fields and every COICOP/`b`/`p` spending code) exist in both new years.
- **File names:**
  - 2023: `dvhh_ukanon_v2_2023.tab`, `dvper_ukanon_202324_2023.tab`, `rawper_ukanon_final_2023.tab`.
  - 2024: `dvhh_uk_anon_v3_2024.tab` (a `v2` sits beside it; **use v3**, the later release), `dvper_uk_anon_2024.tab`, `rawper_uk_anon_2024.tab`.

  `load5lcfs` hard-codes five years. Worth turning into a year → files table and looping.
- **Checked for 2022, 2023 and 2024:**
  - the raw and derived person files line up on case and person;
  - there's exactly one reference person per household, in household order;
  - `a094`, `a121`, `gorx`, `a062`, `a065p`, `a055` (months 1–12; no ">20" codes) and the reference person's `a006p` / `a206` use the same codes as before. So `recode_marital`, `recode_lcf_empstat`, `map_age_hrp` etc. work unchanged.
- **Accommodation type (`a116`) is blank in 2023 and 2024 too.** That's 5 of 7 years, so section 1a above gets worse. Drop accommodation from LCF matching, or make it neutral when missing.
- **The gross income top-code keeps rising:** `p344p` maxima are £2,519 (2022), £2,722 (2023) and £3,030 (2024), with about 4% of households at the cap. `Common.TOPCODE = 2420.03` is out of date. Top-code per year after uprating, or drop the fixed constant.
- **Sample:** 2024 has a Scottish boost (863 Scottish households vs 523 in 2023), which is good for matching. Any per-year sample assumptions (e.g. reweighting by year) should allow for it.
- **`year` spans two calendar years** in each file (e.g. 2024: 3,778 in 2024 and 1,217 in 2025). `uprate_incomes!` uses `year` + `month`, so that's right, and the indexes cover 2025.
- **Spending totals:** run the existing `checkdiffs` ("health", "total spending") on the new years. They'll show whether any COICOP code kept its name but changed content.
- **`ConsumptionData.jl:306`:** the VAT fudge factor is calibrated on 2022 data; recalibrate after adding years.

## SHS 2023

- **Variables:** every variable `SHS.create_subset` selects exists in `shs2023_social_public.tab`. The council codes (32 values, letters and digits) and the codes for tenure, accommodation, household type, economic status, ethnicity and occupation are unchanged. The only difference is a fixed typo in a `hihsoc` label. (The `dictionaries` entry for 2023 `council` looks garbled, but the data is fine.)
- `hihecon` codes 7 and 12 don't appear in 2023, which is harmless.
- **Change:** `create_shs(2019:2022)` → `2019:2023` (or `2020:2023`). The year-to-path rule in `loadshs` already finds `2324/tab/shs2023_social_public.tab`.
- **Worth considering:** the SHS now has an `la_wt` (local authority) weight. `hack_income_field_to_sample_freqs` builds its own sampling frequencies from `scottish-la-targets-2024.tab`; `la_wt` might do this better.
- **Stale comment:** `create_subset` says `scodefind` fills 66 missing council areas at random, but that code is commented out. Missing councils are now dropped by `dropmissing!`.

## WAS

- **Nothing to add:** round 8 (2020–22) is the newest on disk and is already in the wave lists.
- When round 9 arrives:
  - add it to `WAS_WAVE_HH` / `WAS_WAVE_PERS`;
  - check `renwas!` handles `r9` names;
  - check the round-specific branches in `create_subset` (`wave >= 7`, `wave < 8`, `totalwlth` vs `totwlth`, `dvpinpval_old_aggr`): these changed between rounds 7 and 8, so expect more renames.
  - Load round 8 (and 9) metadata into `dictionaries` too.
- **The panel issue (1d) grows with each round.**

**Update 8 Dec 2026:** accommodation type (`a116`) removed from the LCF match score (`LCF.model_row_match`), which resolves the LCF part of 1a.

**Update 8 Dec 2026 (2):** fixed the SHS single-pensioner composition (`hhtype_new` 8 → (1,1)) and the WAS lone-parent composition (the bug was on the FRS side, `model_was_map_household_composition`: `single_parent` now (2,2)). WAS now uses round 8 only, without bedrooms and dwelling type in the score; `create_was_matches` fixed.
