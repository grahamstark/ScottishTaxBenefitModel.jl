# Affordability measures: log, December 2026

Notes on the housing affordability measures added to ScotBen in December 2026,
the review of the first version, the problems the base-case output turned up, and
(separately, at the end) the legal aid test fix from the same session.

## 1. What's calculated

For every household, `Results.aggregate!` calls `calc_affordability!`, which fills
`hres.affordability`: a `Dict` from `AffordItem` (in `Definitions`) to an
`AffordabilityArray` of measures (in `Affordability`).

**Measures** (`Affordability.AffordabilityMeasures`):

| Measure | Definition | Units |
|---|---|---|
| `cost_income_ratio` | 100 × cost / income | % of income |
| `residual_income_level` | income − cost − poverty line | £ per week; negative means the cost leaves the household below the line |

**Costs and the income each goes with** (`Results.calc_affordability!`). The pairing is
the important part: it's written down once, in a small table in that function.

| Item | Cost | Income | Measures |
|---|---|---|---|
| `aff_gross_rent` | `hh.gross_rent` | BHC net income | ratio |
| `aff_net_rent` | gross rent − housing benefits | BHC net income − housing benefits | ratio |
| `aff_gross_housing_costs` | rent + mortgage interest + other charges + water | BHC net income | ratio and residual |
| `aff_net_housing_costs` | the above − housing benefits | BHC net income − housing benefits | ratio |

The rules behind the table:

- **Gross costs go with income that includes the help with housing; net costs go
  with income that excludes it.** Otherwise HB/UC is counted twice: once by reducing
  the cost and again in the income.
- **Ratios use BHC income, not AHC.** AHC income already has the housing costs taken
  off, so cost/AHC double counts (a household spending half its income on rent would
  show 100%). This matches HBAI and the usual "30% of income" rule.
- **The residual measure is only used for the full housing bill.** BHC income minus
  gross housing costs is AHC income, so the measure is AHC income compared with the
  **AHC** poverty line, scaled to the household with the **AHC** equivalence scale.

**Housing benefits** (`Results.total_housing_benefits`) are HB + DHP + the housing
part of UC. The UC housing element is part of *maximum* UC: when the award is tapered
or capped below it, only the award counts (`min( housing_element, UC award )`).
Housing is treated as the last part of UC to be withdrawn.

**Undefined values are `NaN`, not 0:**
- a ratio when income is zero or negative;
- any measure not asked for for that item.

A 0 would read as "perfectly affordable", which is exactly wrong for households with
no income. Skip `NaN`s when averaging (`filter(!isnan, …)`).

## 2. Settings

| Setting | Default | Notes |
|---|---|---|
| `poverty_line` | 432.0 | BHC, 2-adult equivalent: 60% of the FYE 2025 UK BHC median (£719), HBAI. |
| `poverty_line_ahc` | 374.0 | AHC, 2-adult equivalent: 60% of the FYE 2025 UK AHC median (£623), same HBAI release. Used for the residual measure. |

Both are un-uprated FYE 2025 figures.

**Superseded (14 December):** these settings have been replaced by `poverty_line_bhc` /
`poverty_line_ahc` (uprated to 2026 Q4) and `modelled_poverty_line_bhc` /
`modelled_poverty_line_ahc`. The line is chosen with `get_default_poverty_line`.
Affordability is only calculated with `pl_from_official` or `pl_pre_computed`. See
`session-log-2026-12-14.md`, section 2.

Scaling to the household: `line × hh_eq_scale / TWO_ADS_EQ_SCALES` (the 2-adult
scale is 1.5 BHC, 1.72 AHC). An earlier version left out the division, so every
household's line was 50% too high.

## 3. Output

`STBOutput` adds five columns to the household frames (`hh_1.csv`, …):

- `aff_gross_rent_cost_income_ratio`
- `aff_net_rent_cost_income_ratio`
- `aff_gross_housing_costs_cost_income_ratio`
- `aff_net_housing_costs_cost_income_ratio`
- `aff_gross_housing_costs_residual_income_level`

They start as `NaN`, and `NaN` is written through, so undefined values stay undefined
in the CSVs. Only (item, measure) pairs with a column are written.

### Summary tables

`summarise_frames!` now returns an `affordability` field (one per system), built by
`STBOutput.affordability_summary( hh; by=:tenure, weight=:weight )`. `dump_summaries`
writes three kinds of file:

- **`affordability-ratios-summary-N.csv`:** one row per ratio measure and group
  ("All", then each tenure). Columns:
  - `households` (weighted);
  - `pct_with_cost`;
  - `pct_no_income` (undefined);
  - `median` (of households with a cost and a positive income);
  - `pct_over_30`, `pct_over_50`, `pct_over_100` (% of *all* households in the
    group above that share of income).
- **`affordability-residuals-summary-N.csv`:** for the residual measure: median
  (£pw), % below zero (left below the AHC poverty line after paying for housing),
  % more than £100 below.
- **`affordability-bands-MEASURE-N.csv`:** histogram-like tables, made by
  `affordability_bands( hh, col )`. Rows are bands, columns are groups, and values
  are % of the group's weighted households, so each column adds to 100.
  - Ratio bands: No cost; No income (undefined); under 10%; 10–20; 20–30; 30–40;
    40–50; 50–75; 75–100; 100% or more.
  - Residual bands: below −£200; −£200 to −£100; −£100 to −£50; −£50 to £0; £0 to
    £50; £50 to £100; £100 to £200; £200 to £500; £500 or more.

  The breaks are constants at the top of the section (`AFFORD_RATIO_BREAKS`,
  `AFFORD_RESIDUAL_BREAKS`), so they're easy to change.

**Why shares and medians, not means:** a handful of households have incomes of a
few pence a week (see 4.1), giving ratios in the hundreds of thousands of percent.
A mean would be meaningless; shares over a threshold and medians aren't affected.

### Base case, 2025/26 Scottish system (sample, December 2026 data)

From `tmp/affordability/summary-sample/` (not committed; FRS-derived).

| Measure (all households) | % with cost | Median ratio | % over 30% | % over 50% | % over 100% |
|---|---|---|---|---|---|
| gross rent | 36.4 | 21.5 | 9.1 | 2.5 | 0.6 |
| net rent | 22.7 | 17.5 | 4.1 | 1.4 | 0.6 |
| gross housing costs | 99.3 | 8.7 | 10.7 | 3.1 | 0.8 |
| net housing costs | 98.9 | 2.5 | 5.3 | 1.8 | 0.8 |

0.6% of households (weighted) have zero or negative income, so their ratios are
undefined.

Residual income after housing costs, relative to the AHC poverty line: median £303
a week. 12.1% of households are below the line after paying for housing: council
21.4%, housing association 20.3%, private unfurnished 21.9%, private furnished 27.2%,
mortgaged 5.2%, owned outright 7.3%.

## 4. Problems found in the base-case output

### 4.1 Huge ratios: tiny incomes, not negative ones

- **Size:** the largest `aff_gross_housing_costs_cost_income_ratio` values (up to
  979,934%) come from households with BHC net incomes between £0.0003 and about £4 a
  week. Negative incomes give `NaN`, not outliers.
- **Count:** 62 households (18,440 weighted, 0.7%) have a ratio over 100%; 45 of
  them rent.
- **Benefits:** 47 of the 62 get no HB or UC, only Council Tax Reduction, typically
  a private renter with a few pence of savings interest.
- **What to do:** use the summaries in section 3 rather than means.
- **Still open:** whether these households are really ineligible (students, no
  recourse to public funds, capital over the limit) or not taking up benefits that
  the model takes from reported receipt. That's a take-up/eligibility question, not
  an affordability bug.
- **Possible addition:** a minimum income in `calc_affordability_of` below which
  the ratio is `NaN`. Not done.

### 4.2 Negative ratios: `water_and_sewerage = −1`

- **What's wrong:** six households had small negative ratios, and their AHC income
  was £1 *above* their BHC income.
- **Count:** 22 Scottish households have `water_and_sewerage = −1`: 21 in 2024 and
  1 in 2020.
- **Cause:** `HouseholdMappingFRS_Only.jl:445` uses `safe_assign( hh.cwatamtd )`,
  and `safe_assign` returns −1 when the FRS value is missing. It isn't Northern
  Ireland: all 22 are coded Scotland, and the NI branch sets 0.0 directly.
- **Fix (needs a data rebuild):**
  - use `safe_assign( hh.cwatamtd, 0.0 )`, or better, a typical charge for the
    council tax band;
  - the effect is £1 a week on those households' AHC incomes.

### 4.3 Undefined written as 0

The first version of the output columns started at zero and skipped `NaN`s, so
undefined ratios came out as 0 ("no burden") for the 92 households (16,194 weighted)
with zero or negative income. Fixed: the columns start as `NaN` and `NaN` is written
through.

### 4.4 Bugs fixed in the first version

- The key `gross_cost_ratio` didn't match the enum (`cost_gross_ratio`), so every
  household run failed with `KeyError`.
- `gross_housing_cost` was undefined (the enum value had an `s`).
- The `heating` item was in the enum but never filled in (`KeyError` for anything
  looping over items). It has been removed until fuel costs are modelled. Adding it
  back is one enum value plus one row in the `calc_affordability!` table: fuel spend
  against BHC net income (the 10% rule), or the Scottish residual definition (AHC
  income after fuel against 90% of the MIS).
- The poverty line scaling (section 2).
- The three measures were applied to every cost whether or not they made sense,
  e.g. cost / AHC income. Each item now lists its own measures.
- `aggregate!` now takes `( hres, hh, settings )`; `test/ubi_tests.jl` was updated.
- Enum values renamed with an `aff_` prefix, so `gross_rent` (the enum value) can't
  be confused with `hh.gross_rent` (the field).

### 4.5 Smaller points still open

- `hh.gross_housing_costs` (from the FRS) and `hres.gross_housing_costs`
  (calculated) have the same name but differ.
- `hres.affordability` is a `Dict` per household. A fixed struct or matrix would
  allocate less over many runs. It's fine for now.
- `hdiff` takes in the affordability columns; undefined values show up as `NaN`
  differences.

## 5. Tests

`test/affordability_tests.jl`:
- unit checks of `calc_affordability_of`: ratios, residuals, measures not asked for,
  zero and negative income;
- three example households as private renters, checked by hand: gross and net rent
  ratios, net rent, and the residual equal to AHC income minus the household's AHC
  line.

## 6. Minimum Income Standard (MIS) as a second line

Added December 2026, ported from the FES rent-affordability work. MIS is the budget,
AHC, that a family needs for a minimum acceptable standard of living (CRSP/JRF). It
gives a second residual measure beside the poverty line: one that depends on who is
in the household rather than on a scaled 2-adult line.

### Where things are

| What | Where |
|---|---|
| The budget: components, age bands, benefit unit → MIS family, CPI uprating | `src/MinimumIncomeStandard.jl` (no comparison with income in here) |
| Household MIS, £pw (sum over benefit units) | `hres.mis_ahc`, set in `SingleHouseholdCalculations.do_one_calc` before `aggregate!` |
| The comparison | measure `mis_residual_level` in `Affordability`, on `aff_gross_housing_costs` only, in `Results.calc_affordability!` |
| Status on any residual measure | `Affordability.affordability_status( residual, cost )` |
| The cost each item measures | `Results.affordability_cost( hres, hh, item )`, used by the calculation and the output |

### Definition

`mis_residual_level = BHC net income − gross housing costs − (MIS + childcare)`
`= AHC net income − childcare − MIS`.

MIS AHC leaves out rent, council tax, water and childcare. Council tax is already off
BHC income (net of CTR), water and other housing costs are in gross housing costs, and
childcare (`person.cost_of_childcare`, summed over the household) is added to the line
when `mis_deduct_childcare` is true. That is the same as taking it off income, and it
leaves one income per cost, as the pairing table needs.

**Household MIS** is the sum of each benefit unit's MIS: no allowance for sharing
between units, so it's the upper bound of the household's needs.

**Families.** A benefit unit's adults (1 or 2) and its children's ages. Pensioner
family: no children and every adult over state pension age, from the system's
`age_limits` (checked the same way as elsewhere in the model), so it follows the rise
from 66 to 67. Children by age: infant 0-1, preschool 2-4, primary 5-10, secondary 11+;
dependent children aged 16-19 are costed as secondary. Families larger than CRSP's
largest published sizes (lone parent + 3, couple + 4) keep the largest baseline, and
extra children still add their child element and mileage.

**Prices.** The 2026 values are in April 2026 prices (`price_year = 2026`,
`price_q = 2` in `MISParams`). Every £ amount is multiplied by
CPI(`to_y`, `to_q`) / CPI(2026 Q2), from `indexes.tab`, so runs priced after April 2026
are uprated and earlier ones deflated. Ages and miles aren't uprated; motoring is
uprated through its £ per mile. The uprated values are made once per target quarter
(`mis_params( settings )`, cached and locked, so threads share them) rather than per
household.

### Status

For a residual measure, `affordability_status` gives:

| Status | Meaning |
|---|---|
| `afford_ok` | residual ≥ 0 |
| `afford_cost_induced` | residual < 0 but residual + cost ≥ 0: above the line before housing costs, below after |
| `afford_low_income` | below the line even with no housing costs |
| `afford_undefined` | measure not calculated |

The cost is gross housing costs (rent, mortgage interest, water and other charges),
so "cost induced" means housing-cost induced. The status also works for the
poverty-line residual.

### Settings

| Setting | Default | Notes |
|---|---|---|
| `do_mis_calculations` | false | Off by default: existing runs are unchanged. |
| `mis_deduct_childcare` | true | Add childcare to the MIS line (i.e. take it off income). |
| `affordability_by` | `"tenure_group"` | Household frame column the affordability summaries are grouped by. |

Affordability used to be skipped unless a fixed poverty line was set. It now runs if
either a poverty line or MIS is available, and leaves the other's residual as `NaN`.

### Output

- Household frame: `mis_ahc`, `aff_gross_housing_costs_mis_residual_level`, and a
  status column for each residual measure (`..._residual_income_level_status`,
  `..._mis_residual_level_status`). The status columns come after `num_children`,
  so `hdiff` doesn't try to subtract them.
- `affordability-residuals-summary-N.csv` now also has `pct_cost_induced` and
  `pct_low_income`, which add up to `pct_below_zero`. A residual measure that
  wasn't calculated for any household (no poverty line, or MIS off) gets no rows and
  no band file.
- Grouping: one set of summary and band files, grouped by the household frame column
  in `settings.affordability_by` (the `by` argument of `affordability_summary` and
  `affordability_bands`). Default `tenure_group`: private renters, social renters,
  owner occupiers, other (rent free, squats, missing), from
  `Definitions.tenure_group`, in that order, after "All". `tenure` gives the detailed
  tenure types; `nothing` gives "All" only.
- Weights: `affordability_summary( hh; weight = :weight )` (households, the default)
  or `weight = :weighted_people` (people).

### Known gaps against CRSP's reference totals

All under £1/wk (about 0.1% of the budget), left unresolved and listed in
`test/minimum_income_standard_tests.jl` so they can't grow unnoticed:
- any household with a child aged 2-4: about 77p low (the totals imply a preschool
  element of 79.57; 78.80 is used);
- 3+ children including one of secondary age: a further 45p high against that;
- lone parent with an infant: 4p low.

The couple + infant total is tested against CRSP's workbook (656.35), not the
published headline (668.66), which the components don't reproduce.

### Tests

- `test/minimum_income_standard_tests.jl`: the 11 CRSP 2026 reference families;
  components; the big car rule; ages 16-19; families above the largest published size;
  uprating (every budget scales by the factor; the factor is the CPI ratio from
  `indexes.tab`); example households (working-age and pensioner single, couple with
  two children, multi-benefit-unit).
- `test/affordability_tests.jl`: the measure and status rules; MIS off by default;
  example renters with and without the childcare deduction, through `do_one_calc`, the
  household frame and `affordability_summary` with both weights.

## 7. Separately: legal aid test failure (`legal_aid_calculations_tests.jl`, "New Costs Model")

- **Error:** `TypeError: non-boolean (Missing) used in boolean context` at
  `LegalAidData.jl:824`.
- **Cause:**
  - the model now uses data years 2019 and 2021–2024 (`included_data_years`);
  - `scottish-slab-legalaid/civil-legal-aid-probs-scotland-map_to_slab.tab` only had
    2019 and 2021–2023;
  - probabilities are joined on (year, household, person), so all 2024 people got
    `missing`.
- **Fix:** re-ran `run_regressions_map_to_slab_version` in
  `regressions/civil-problems-scjs.jl` against the new data.
  - It was done as a scratch copy with the two `/mnt/data/NINE/datasets/` writes
    taken out, so nothing in the live data was touched.
  - The new file has 3,325 people for 2024.
  - For 2019–2023, every person in the old file is still there. Probabilities mostly
    differ by under 0.001 because a few characteristics changed in the rebuilt FRS
    data; the largest single change is 0.13.
  - The 2024 means are in line with other years (e.g. "any problem" 0.293 vs 0.292).
  - With the new file all legal aid tests pass.
- **To install:** copy the new file over the old one in
  `artifacts-dec-2026/scottish-slab-legalaid/`.
- **Script problem:** `civil-problems-scjs.jl` only runs in an interactive session.
  It includes `scripts/comparisons_skeleton.jl`, which uses `@usingany` from the
  startup file. Replacing the include with `using .DataSummariser, .Definitions` is
  enough. Worth fixing, and noting in `docs/updating-guide.md` section 9.
