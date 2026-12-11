# Updating ScotBen: data, weights and uprating

Draft, 8 December 2026. Written from the code as it stands on `claude-dev`, ahead of the
2024/25 FRS update. Steps marked **(check)** haven't been run in this form yet. Confirm or
correct them as we go through the update, so the next update can follow this guide exactly.

This replaces the update parts of `master-doc-adding-data-and-uprating.md` (2025) and
`UPDATE-STEPS-FRIDAY-MORNING.md`. Both describe files and steps that have since changed;
for instance, `HouseholdMappingFRS_HBAI.jl` and `matching/matching.jl` no longer exist.
Parameter updates (tax and benefit rates) are a separate job and aren't covered here.

## 0. Rules that apply throughout

- **Licensed data stays private.** Anything derived from FRS, LCF, SHS, WAS, SCJS or
  SLAB records is *restricted*:
  - never commit it to git;
  - never put it in `Artifacts.toml`;
  - never put it at a public URL.

  `Datasets.toml` records which datasets are restricted. Before publishing, check
  every dataset against it (see section 9).
- **Never contact the data providers** (UKDS, ESRC, SLAB, NRS) from scripts or tools.
- **Never overwrite the data the model is using.** Every build step writes to a
  new, dated directory. Point the model at it with `DataStore.use_local_data` only once
  it's complete.
- **Keep the test suite running** throughout.

## 1. Order of work

Each step needs the ones before it.

| # | Step | Code | Output |
|---|---|---|---|
| 1 | Get and unpack the raw survey data | — | `/mnt/data/{frs,lcf,shs,was}/<year>/tab` |
| 2 | Check the new year for changes in variables and codes | `dictionaries` DB, section 3 | notes, code fixes |
| 3 | Build the UK-wide FRS model data | `scripts/create_data_to.jl` | `model_{households,people}-<first>-<last>-w-enums-2.tab` |
| 4 | Cut the Scottish and UK subsets | `scripts/create_frs_subsets.jl` | `scottish-frs-data/`, `uk-frs-data/` |
| 5 | Update `augdata` (indexes, historic benefits, LHA, LA targets) | by hand | `augdata/` |
| 6 | Update the national weighting targets (if the target year moves) | `src/targets/scotland-<year>.jl` | target vector |
| 7 | Run the LCF, SHS and WAS matching | `MatchingLibs.create_*_matches` | `scottish-{lcf,shs,was}-*/matches.tab, dataset.tab` |
| 8 | National weights, LA weights, wage relativities | `create_full_artifacts_set.jl` | `weights.tab`, `weights-la.tab`, `local-nomis-frs-wage-relativities.tab` |
| 9 | Disability and legal aid regressions | `create_all_disability_regressions`, `regressions/civil-problems-scjs.jl` | `disability/`, `scottish-slab-legalaid/` |
| 10 | Tests, validation against published totals | `test/`, `scripts/hbai-scotben-compares.jl` | — |
| 11 | Version, package and distribute | `Datasets.toml`, `Project.toml` | new data version |

**The matches and the weights are keyed on FRS household IDs.** Rebuilding the FRS
(step 3) invalidates steps 7–9, even for years that haven't changed. Rerun them all.

## 2. Raw data (step 1)

- **Download:** from UKDS, by hand, in tab-delimited format.
- **Unpack:** into `/mnt/data/<survey>/<dir>/`, with the `.tab` files in `tab/` and the
  documentation in `mrdoc/`. The directory naming differs by survey:

  | Survey | Directory | Example file |
  |---|---|---|
  | FRS | calendar year the survey starts: `frs/2024` | `frs/2024/tab/adult.tab`, `frs2425.tab` |
  | LCF | two-digit pair: `lcf/2425` | `dvhh_uk_anon_v3_2024.tab` |
  | SHS | two-digit pair: `shs/2324` | `shs2023_social_public.tab` |
  | WAS | `was/` with wave/round files | `was_round_8_hhold_eul_may_2025_230525.tab` |

### Raw Data Metadata

load the variable lists and code lists into the `dictionaries` schema
  (`psql -U postgres vw`). 
  
  The metadata is loaded by:

1. in the `mrdocs` directory of each new dataset, unzipping the 'ukda_data_dictionaries.zip' file (should always be there) into `allissue` (this is just where these files traditionally lived);
2. converting the `.rtf` files in `allissue` to text. You can do this using LibreOffice with `soffice --headless --convert-to txt:tab *.rtf` in `allissue`;
3. running an ancient Ruby library over the data. This library can be found at `/opt/rubylibs/` (which should be in the Ruby load path). An example driver is `/mnt/data/ukds_dics/src/load_shs.rb`; this loads one year's SHS metadata. The Ruby library parses the `txt` versions of the UKDS schema files and loads them into the Postgres `dictionaries` database. The ruby code requires the `sequel`, `pg` and `sequel_pg` gems to be installed, and the connection settings at the top of `/opt/rubylibs/ukds_schema_utils.rb` to match the local Postgres.

#### Metadata Coverage today

  - FRS 2003–2024;
  - LCF 2009–2024;
  - SHS 2016–2020 and 2022–2023;
  - WAS waves 1–7 only (round 8 missing).

#### Metadata TODOs

1.  make the Metadata loading  much more regular and maybe port to Julia;
2. load all metadata for every dataset we have, not just the main ones.

## 3. Checking a new year (step 2)

Do this before building. It's quicker to find changes in the metadata than in failed
builds. Compare the new year with the previous one.

1. **Variables dropped or renamed** in the tables the code reads:
   ```sql
   with a as (select lower(tables) t, lower(name) n from dictionaries.variables
              where dataset='frs' and year=2023),
        b as (select lower(tables) t, lower(name) n from dictionaries.variables
              where dataset='frs' and year=2024)
   select 'GONE', * from (select * from a except select * from b) x
   union all select 'NEW', * from (select * from b except select * from a) y;
   ```
   Then grep the code for each dropped name. For the FRS, that means
   `src/HouseholdMappingFRS_Only.jl` and `src/frs_hbai_creation_libs.jl`. For the
   others, `src/matching/{LCF,SHS,WAS}.jl`.
2. **Recoded variables:** the same query on `dictionaries.enums` (value and label).
   Benefit and income codes matter most. Check them against `Incomes.jl`.
3. **File structure:** the headers of the new `.tab` files. File names change
   (`ukanon` → `uk_anon`, version suffixes), and the LCF sometimes issues two versions
   of a file. Use the later one.
4. **Value counts** of the variables used in matching. A variable can exist but be
   blank, as LCF `a116` (dwelling type) is from 2020 on.

What the check found for the current update is in `matching-review.md`, under "Adding the
new survey years":
- **FRS 2024/25:** no changes the code needs.
- **LCF 2023/2024:** same structure; new file names.
- **SHS 2023:** same codes.
- **WAS:** nothing newer than round 8.

Year-specific code already in place:
- **FRS `INTDATE`:** text up to 2023/24, then a day count
  (`parse_frs_date` in `HouseholdMappingFRS_Only.jl`).
- **2021 renames:** `nssec20`, `soc2020`, `alimony` (`create_data`).
- **Combined-file mortgages:** 3 slots before 2020, 2 after (`mortage_capital_payments`).
- **Year-specific `adult` renames:** `year < 2022` branches in `create_adults`.
- **Timing of some FRS benefit codes:** `Incomes.jl` (e.g. code 124, the cost of living
  payments).

## 4. Building the FRS model data (steps 3–4)

```sh
julia --project=. scripts/create_data_to.jl 2015 2024 /mnt/data/ScotBen/data/rebuild-<date>/2015-2024
julia --project=. scripts/create_frs_subsets.jl /mnt/data/ScotBen/data/rebuild-<date>/2015-2024 \
      2015 2024 /mnt/data/ScotBen/artifacts-<date> both 2024
```

- **`create_data_to.jl`** builds every year from the raw FRS. The raw location is
  `L_FRS_DIR` in `frs_hbai_creation_libs.jl`, currently `/mnt/data/frs/`. It writes the
  two UK-wide files into an explicit directory, which it won't share with live data.
  HBAI is no longer used in the build.
- **`create_frs_subsets.jl`** writes:
  - `scottish-frs-data/{households,people}.tab`: all years, Scotland only;
  - `uk-frs-data/`: one year, all regions.

  It doesn't make the weights files; those come in step 8.
- **Building all years** keeps the files consistent. The model only uses
  `included_data_years`, but the disability regressions use the full UK-wide files.
- **Quick checks after the build:**
  - household and person counts per year (Scottish ~2,500–3,000 households per year);
  - no new `missing` columns;
  - the 2022 duplicate check in `frs_hbai_creation_libs.jl` (~line 260) still passes.

**(check)** `create_frs_subsets.jl` replaced `scripts/create_scottish_subset.jl`. Delete the
old script once the new one has been used for a full update.

## 5. augdata: published statistics (step 5)

`augdata` is public: every file in it must be published statistics. Files the code
reads:

| File | Read by | Update from |
|---|---|---|
| `indexes.tab` | `Uprating.jl` | OBR EFO supplementary tables and SFC forecasts. Quarterly; the header rows give the sources. Currently runs to 2030 Q1. |
| `historic_benefits.csv` | `HistoricBenefits.jl` | DWP benefit and pension rates. Add a row each April. Has 2025 now. |
| `lha_rates_scotland_<yy>_<yy>.csv` | LHA code | Scottish Government LHA rates. Add the new year's file. |
| `brmacodes.csv`, `la_to_brma_approx_mappings.csv`, `brma-<y>-<y>-country-averages.csv` | LHA code | Treated as fixed. |
| `scottish-la-targets-2024.tab` | LA weights (`LocalWeightGeneration`), SHS sampling (`matching/SHS.jl`) | NRS, NOMIS, Census by council. |
| `nomis-annual-hours-and-earnings-by-la.tab` | `WeightingData` (wage relativities) | NOMIS ASHE by local authority. |
| `scottish-las-shs-ons-names.tab` | `Definitions.LA_NAMES` | Fixed unless councils change. |
| `popn-targets-wales-2020-2040.csv` | Welsh weights script | StatsWales. |

- The `pip_…` and `dla_…_from_stat_explore.csv` loaders in `HistoricBenefits.jl` are
  commented out, so those files aren't needed.
- **(check)** `docs/augdata-contents.md` is out of date. Replace it with this table.
- Some constants read `augdata` when the package is compiled (`LA_NAMES`,
  `HISTORIC_BENEFITS`, `DEFAULT_BRMA_2021`). After changing those files, force
  recompilation: touch a source file, or restart Julia.

## 6. National weighting targets (step 6)

Only needed when `weighting_target_year` moves. It's currently 2027, set in
`settings/defaults.toml`.

- **Targets:** a 2027 target vector is a Julia file, `src/targets/scotland-2027.jl`. It
  holds the targets, `initialise_target_dataframe_scotland_2027` and
  `make_target_row_scotland_2027!`.
- **Workfiles:** the 2027 workfiles are in `data/targets/dec-2026-updates/`
  (`target-generation.ods`, `target_calcs.jl`). The comment at the top of
  `scotland-2027.jl` says `jan-2027-updates`, so correct one or the other.
- **Sources:**
  - NOMIS (employment, unemployment);
  - NRS population projections (single year of age, sex);
  - NRS household projections (household types);
  - the Scottish Government's housing stock by tenure;
  - Stat-Xplore and SSS (benefit caseloads).

  Scale each to the target year, to household or all population as the row requires.
- **Adding a target year:**
  1. copy the newest `scotland-<year>.jl`;
  2. include it in `Weighting.jl`;
  3. add a `weighting_target_year == <year>` branch in Weighting.jl's target selection
     (~line 90).
- **Known problem:** in the 2027 set, the disability row (49) can't be met within weight
  bounds of 0.6–6. The deferred plan is to gross to the 2024 caseload and impute the
  rest. Check again with the new sample.
- **Keep the workfiles out of git** where they contain anything restricted. Their
  status is still to be confirmed (see the TODO in section 12).

## 7. Matching LCF, SHS and WAS (step 7)

- **Code:** `src/MatchingLibs.jl`, with the survey code in `src/matching/`.
- **Output:** each match writes `matches.tab` (FRS household → ranked donors) and
  `dataset.tab` (the donor data) into its own dataset directory. The model reads them
  through `ConsumptionData`, `SHSData` and `WealthData`.

Before running, set the years each survey uses:

| Survey | Where the years are set | Now | For this update |
|---|---|---|---|
| LCF | `LCF.LCF_YEARS`; file names per year in `LCF.LCF_FILES` | 2021–2024 (Dec 2026; was 2018–2022) | add the new year's three files (derived household, derived person, raw person) to `LCF_FILES`, using the latest release of each, and add the year to `LCF_YEARS`. |
| SHS | `SHS.SHS_YEARS` | 2019, 2022, 2023 (Dec 2026; was 2019–2022) | add the year. `loadshs` finds the file from the year. |

2020 is left out of both LCF and SHS because of Covid. There's no 2021 SHS.
| WAS | `WAS.MATCHING_WAVE` (one wave only; files listed in `WAS_WAVE_HH`, `WAS_WAVE_PERS`, in `WAS.DIR`) | round 8 (wave 7 before Dec 2026) | set to the new round; check the round-specific branches in `create_subset` (variable renames such as `totalwlth`, `totalpen_aggr`, `dvpinpval_old_aggr`). |

Run with the FRS data from step 4 in use, and with matching, weighting and secondary data
turned off (as `create_full_artifacts_set.jl` sets up):

```julia
MatchingLibs.create_lcf_matches( joinpath( outroot, "scottish-lcf-expenditure" ))
MatchingLibs.create_shs_matches( joinpath( outroot, "scottish-shs-data" ))
MatchingLibs.create_was_matches( joinpath( outroot, "scottish-was-wealth" ))
```

Known problems (details in `matching-review.md`):
- **WAS round 8 (2020–22) was a telephone survey** (Covid). Housing items (house type,
  flat type, furnished, bedrooms) were fed forward from earlier rounds and are blank for
  ~96% of households in the released file, so bedrooms and dwelling type were dropped
  from the WAS score (Dec 2026). They could be recovered from earlier rounds via
  `caser7`, `caser6`, … (about two-thirds from round 7 alone).
- **WAS pension wealth:** round 8 uses ONS's revised defined-benefit valuation (ONS,
  "Estimating defined benefit pension wealth in Great Britain", 6 Dec 2024). Applied to
  round 7 it cuts mean pension wealth by 34% and the median by 16%, so imputed pension
  wealth isn't comparable with data built from wave 7. Say so in release notes.
- **Neither SHS's random sampling nor the matching tie-breaks are seeded**, so reruns
  differ. Seed them before comparing old and new matches.
- **LCF `Common.TOPCODE` (£2,420.03)** is older than the current gross income top-codes
  (£2,519, £2,722, £3,030 for 2022–2024).
- **LCF dwelling type** (`a116`) was dropped from the score on 8 December 2026.

After matching:
- check the donor years are spread sensibly;
- check the LCF spending totals (`checkdiffs`).
- `ConsumptionData.jl:306` has a VAT fudge factor calibrated on the 2022 LCF.
  Recalibrate it.

## 8. Weights and local data (step 8)

All of these are in `scripts/create_full_artifacts_set.jl`:

1. **National weights:** `FRSHouseholdGetter.extract_weights_and_deciles(settings, "weights")`
   → `weights.tab`. This is only valid for the exact `included_data_years`.
2. **LA weights:** `create_la_weights(settings)` → `weights-la.tab`.
3. **Wage relativities:** `LocalWeightGeneration.create_wage_relativities(settings)` →
   `local-nomis-frs-wage-relativities.tab`.

**Things to change in that script for this update:**
- `DATA_YEARS = [2019,2021,2022,2023]`. Decide the new sample:
  `[2021,2022,2023,2024]` keeps a 4-year window. Then set the same in
  `included_data_years` in `settings/defaults.toml`.
- The data version handling still uses the old `SCOTBEN_DATA_VERSION` and
  `SCOTBEN_DATA_DEVELOPING` environment variables. Under `DataStore`, use
  `DataStore.use_local_data(<new dir>)` instead, and set versions in `Datasets.toml`
  (section 11). **(check)** Rewrite the script that way before running it.
- The weighting method name changed in SurveyDataWeighting 2.0: `constrained_chi_square`
  is now `bounded_chi_square`. `settings/defaults.toml` has the new name, but an old
  `LocalPreferences.toml` may still contain `weight_type = "constrained_chi_square"`.
  Remove that `[preferences.ScottishTaxBenefitModel]` block; it's no longer read.
- Check that the weights converge and stay within bounds, and that the weighted totals
  match the targets. `Weighting.generate_weights` asserts both.

## 9. Regressions (step 9)

- **Disability take-up candidates** (`scripts/create_all_disability_regressions.jl`):
  - it reads the **UK-wide** files from step 3; change the `hhfile` and `peoplefile`
    names (`…-2015-2023-…` → `…-2015-2024-…`) and `input_dir`;
  - it writes `positive_candidates_*` and `negative_candidates_*` into `disability/`;
  - a data-year dummy for the new year is added automatically;
  - look at the regression output (`docs/disability_regressions-*.txt`) for anything
    odd.
- **Legal aid** (`regressions/civil-problems-scjs.jl`, optional):
  - it reads SCJS files listed by hand (lines ~62–65) and `mm23_edited.csv`;
  - add a new SCJS year to the list if there is one;
  - it writes `civil-legal-aid-probs-scotland-map_to_slab.tab` into
    `scottish-slab-legalaid/`.

## 10. Tests and validation (step 10)

- **Full test suite:** `] test`. Tests with hard-coded values that move with each
  update are marked `CHANGEME`, e.g. in `test/uprating_tests.jl`.
  `test/weighting_tests.jl` sets `included_data_years` explicitly (lines 83–95), so
  update those lines too.
- **Aggregates:** compare the weighted totals with published figures:
  - income tax receipts (HMRC/SFC);
  - benefit caseloads and spending (Stat-Xplore, SSS);
  - poverty rates (HBAI).

  `scripts/hbai-scotben-compares.jl` does the HBAI comparison. It's hard-coded to 2023,
  and the HBAI for a new FRS year arrives later than the FRS itself.
- **The new FRS year alone:** compare its benefit receipts against caseloads, e.g. code 62
  (winter fuel) against SSS PAWHP.

## 11. Versions and distribution (step 11)

- **Data versions** are in `Datasets.toml`, one per dataset, independent of the package
  version. Bump the version of every dataset that changed.
- **Restricted datasets:**
  - `scottish-frs-data`, `uk-frs-data`, `disability`, `scottish-lcf-expenditure`,
    `uk-lcf-expenditure`, `scottish-shs-data`, `scottish-was-wealth`, `uk-was-wealth`,
    `scottish-slab-legalaid`.
  - Package them as `.tar.gz` and record the sha256 in `Datasets.toml`.
  - Send them only to licensed users, who install with
    `DataStore.install_data_from_file`.
- **Public datasets** (`augdata`, `example_data`, synthetic data) go out as Julia
  artifacts (`Artifacts.toml`).
- **Bump the package version** in `Project.toml` when the code changes. Tag and register
  it as usual.

**Warning about `scripts/artifacts-bulk-upload.jl`:** its `PUBLICS` list includes
`disability`. Those files contain FRS household and person IDs, weights and modelled
probabilities for every Scottish FRS adult. `Datasets.toml` marks `disability` as
restricted, but the script publishes it to the public artifact server.
`Artifacts.toml` currently lists `disability-v0.1.6` and `-v0.1.7` at a public URL.
Fix the script, and decide what to do about the copies already published, before the
next upload. The script also lists `scottish-was-wealth` and `uk-was-wealth` in
`PUBLICS`; they're uploaded as local only because they're also in `LOCALS`, which is
fragile.

## 12. Known gaps and TODOs

- **Hard-coded paths:** `L_FRS_DIR`, `load5lcfs`, the SCJS list, `/mnt/data/...` in
  scripts. A single paths setting (beside `local_data_dir`) would remove most of the
  hand edits in this guide.
- **Year lists in several places:** `DATA_YEARS`, `included_data_years`,
  `test/weighting_tests.jl`, `load5lcfs`, `create_shs`. Ideally there would be one
  setting.
- **`UpdatingInfo`:** the 2025 doc mentions it in `Definitions.jl`, but it no longer
  exists. Record update dates here instead.
- **`data/targets/dec-2026-updates/`:** check that it holds only published statistics
  before committing it.
- **Load WAS round 8 into `dictionaries`.**
- **Welsh rows in the Scottish LHA files:** every `augdata/lha_rates_scotland_*.csv`
  has 22 Welsh BRMA rows (lines 20–41), left over from an old project. Scottish runs
  never look them up, so deleting them changes nothing. The 2024/25 file's Cardiff row
  is a copy of Caerphilly's.
- **Out-of-date rUK LHA averages:** the rUK parameter files for 2024/25 to 2027/28
  (`params/sys_20*_ruk.jl`) all read `augdata/brma-2023-2024-country-averages.csv`.
  Those figures predate the April 2024 LHA reset, so they're too low (Scotland 1-bed
  £94/wk against Glasgow's £160), and UK-wide runs understate rents above the cap.
  Scottish runs don't use this file.
- **`params/sys_2026_27_scotland.jl` reads `lha_rates_scotland_2025_26.csv`:** it should
  read the 2026/27 file. The Scottish rates are the same (frozen since 2024/25), so
  results don't change.

## Update log

| Date | Update | Data years | Data version | Notes |
|---|---|---|---|---|
| Nov 2026 | income-column rebuild | FRS 2015–2023, sample 2019/21/22/23 | 0.1.7 | `artifacts-new-incomes` |
| Dec 2026 | FRS 2024/25, LCF 2023–24, SHS 2023 | **(fill in)** | | in progress |
