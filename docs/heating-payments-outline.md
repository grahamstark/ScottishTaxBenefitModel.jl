# Modelling heating and fuel payments: outline

Draft, 3 Dec 2026. The aim is a design to agree before any code is written.

Sources:
- [Household Energy Payment 2027 factsheet](https://www.gov.uk/government/publications/household-energy-payment-2027-factsheet-for-households/household-energy-payment-2027-factsheet-for-households) (GOV.UK, 24 Nov 2026, England only);
- [mygov.scot heating and housing](https://www.mygov.scot/browse/benefits/heating-and-housing) and the Winter Heating Payment, PAWHP and CWHP pages it links to.

## 1. The payments

| Payment | Where | Unit | Who | Amount | Recovery |
|---|---|---|---|---|---|
| Winter Fuel Payment (WFP) | rUK | person / couple | over State Pension age (SPA) | £200, or £300 if 80+ | via tax if own income > £35k |
| Pension Age Winter Heating Payment (PAWHP) | Scotland | person / couple | over SPA (born on or before 27 Jun 1960 for 2026/27) | £105.55 to £316.70 (see 3.1) | via tax if own income > £35k |
| Winter Heating Payment (WHP) | Scotland | benefit unit | on a qualifying means-tested benefit **with a condition** (see 3.2) | £62.00 (2026/27; parameter says £59.75) | none |
| Child Winter Heating Payment (CWHP) | Scotland | each child under 19 | highest care CDP or DLA, or enhanced daily living ADP or PIP | £265.50 | none |
| Household Energy Payment (HEP) | England | household | council tax bands A–D (with exemptions) | £100 one-off | none stated |
| Warm Home Discount | GB | household | Guarantee Credit, or supplier's low-income test | £150 off the electricity bill | — |

- Cold Weather Payment no longer exists in Scotland: WHP replaced it.
- Scotland and Wales get Barnett consequentials from the HEP and are "called on" to provide equivalent support. **Today's Scottish budget may announce a Scottish version**, so the HEP design should be general enough to switch on for Scotland with its own parameters.

## 2. What exists now

- **`NonMeansTestedBenefits.calc_winter_fuel!`** (WFP/PAWHP, `sys.nmt_bens.winter_fuel`):
  - three amounts: none, under 80, 80+;
  - splits half and half between a couple only if both are over SPA;
  - zeroes a person's share if their `taxable_income` exceeds the limit;
  - runs in `calc_post_tax_non_means_tested!`, after income tax but **before means-tested benefits**, so it can't see simulated Pension Credit or UC;
  - writes to the `winter_heating_payment` income slot, which is shared by WFP and PAWHP.
- **`sys_2027_28_scotland.jl`** sets PAWHP to the 2025/26 £203.40 / £305.10. The 2026/27 figures are £211.15 / £316.70.
- **`OtherScottishBenefits`** (`other_scottish_benefits.jl`, `sys.other_scottish_benefits`):
  - has the parameters for WHP, PAWHP (4 amounts, £35k limit, qualifying benefits), CWHP and the Warm Home Discount;
  - it's weeklyised, but **nothing reads it yet**;
  - the PAWHP limit is the only income limit, and `weeklyise!` divides it by wpy, which is right if it's compared with weekly income.
- **`Results.AdditionalScottishBenefits`** has result fields for WHP, PAWHP and CWHP, but nothing fills them.
- **Income slots** `winter_heating_payment`, `child_winter_heating_payment` and `cost_of_living_payment` exist. The last is a natural home for the HEP, or add `household_energy_payment`.
- **`ScottishBenefits.jl`** has only SCP and bedroom-tax mitigation so far. It's the right home for WHP, CWHP and PAWHP.

## 3. Proposed rules

### 3.1 PAWHP (Scotland) / WFP (rUK)

The amount depends on (a) whether **each** person over SPA in the household gets a qualifying benefit, (b) living with another eligible person, and (c) age 80+.

1. Compute it per **household**, not per benefit unit, because "lives with an eligible person" means anyone in the household.
2. For each benefit unit with someone over SPA:
   - **Unit gets PC/UC/IS/income-related ESA/income-based JSA ("on benefit"):** one award to the unit: `higher` (£211.15), or `higher_80` (£316.70) if either partner is 80+. It's paid to the head, or to the partner over SPA if the head isn't.
   - **Not on benefit:** each person over SPA gets `shared` (£105.55), or `shared_80` (£158.35) if 80+, **if** someone else in the household over SPA is also not on benefit. Otherwise (alone, or the only other eligible person is on benefit) they get the full `higher` / `higher_80`.
3. **Recovery:** any person with taxable income > £35,000 has their own share zeroed. This replaces the current half-and-half rule with the actual shares.
4. **rUK WFP** has the same shape with the WFP amounts. Couples split it; I believe the rUK sharing amounts are £100/£150 per person, but that's from memory, so check it on GOV.UK. One function, with a parameter struct holding `[shared, shared_80, higher, higher_80]` plus `income_limit`, `qualifying_benefits` and `abolished`, covers both. Fold `OtherScottishBenefits.pension_age_winter_heating_*` into `WinterFuelPayment` so there's one place to set it.
5. **Ordering:** the amount needs to know whether **simulated** PC/UC etc. are in payment, so **move the call after means-tested benefits** (after `calc_universal_credit!`). It's not counted as income for any means test, so moving it creates no circularity. Recovery needs taxable income, which is already computed by then.
6. **Data check:** compare FRS receipts (BENEFITS code 62) with the simulation. Weighted Scottish recipients should match the SSS caseload (take the figure from SSS statistics).

### 3.2 WHP (Scotland, £62)

This is the replacement for Cold Weather Payment, but paid unconditionally every winter. Per benefit unit, in the qualifying week, it's paid if the unit gets:
- **UC:** with the child disability element, or (if no earnings) limited capability for work or limited capability for work-related activity, or a child under 5;
- **Pension Credit:** any award;
- **Income Support / income-based JSA:** a child under 5, or a disability, severe disability, pensioner or child disability premium;
- **income-related ESA:** a child under 5, or the support group or work-related activity group, or a severe or enhanced disability premium, or a pensioner premium;
- **Support for Mortgage Interest:** the same premiums (ignore it; the cases are tiny).

Implementation:
- call after UC and the legacy benefits, reading the UC/legacy intermediate results: elements, LCW/LCWRA flags, premiums, earnings;
- replace `winter_heating_qualifying_benefits::Set` with a small set of boolean parameters, or just code the rule, because the conditions are not "any receipt";
- the result goes to `AdditionalScottishBenefits.winter_heating_payment` and a new income slot (`winter_heating_payment_low_income`?). Don't reuse `winter_heating_payment`, which is the pension one.

### 3.3 CWHP (Scotland, £265.50 per child)

- Per person under 19 receiving the highest care rate of CDP or DLA, or the enhanced daily living rate of ADP or PIP.
- It needs the **rate band**, not just receipt. Check that the disability calculation (or the data) keeps the rate: the bands should come out of the PIP/DLA/ADP/CDP code via `cdp_care`, `adp_daily_living` and so on. Either compare the amount with the top rate parameter, or (better) have the disability functions record the band in the intermediate results.
- It depends only on disability benefits (non-means-tested), so it can run anywhere after them.
- Note the same CDP issue as before: in the FRS, CDP receipts may be recorded against the parent, so assign them to the child first (the whopays/BENEFITS task).

### 3.4 Household Energy Payment (England; possible Scottish equivalent)

- Per household: £100 if `hh.ct_band ∈ {A,B,C,D}`, plus the exemption cases:
  - those on 100% council tax reduction: compute from the CTR result;
  - all-student, all-under-18 and severe mental impairment households: approximate or ignore.
- Parameters: `amount`, `eligible_bands::Vector{CT_Band}`, `include_full_ctr::Bool`, `abolished = true` by default. Have one copy each in the rUK and Scottish systems, so a Scottish version can be switched on today with its own bands and amount.
- Paid to the head of the household's first benefit unit, into an income slot such as `household_energy_payment` (or reuse `cost_of_living_payment`).
- It's one-off: weeklyise it as `amount/wpy` like the others, but flag one-off payments in output, because some users will want them excluded.

### 3.5 Warm Home Discount

It's a bill rebate, not a benefit. Leave it out of incomes. Possibly add it later as a negative on fuel spending in the indirect-tax / expenditure side.

## 4. Cross-cutting decisions

1. **Annual payments in a weekly model:** divide by wpy, as the existing structs do. All of these payments are annual (or one-off).
2. **Income definitions:**
   - none of these count for means tests;
   - none is taxable; WFP/PAWHP recovery is a charge, not tax;
   - HBAI counts WFP and the cost of living payments in household income, so put WFP/PAWHP, WHP, CWHP and HEP in the poverty and inequality income definitions (`Incomes.jl` ~L469 currently excludes CWHP deliberately: reconsider);
   - keep them out of `ALL_TAXABLE_INCOME` and the means-test sets.
3. **Recovery as tax or as a lower benefit?** At present the share is zeroed, which is simplest. If the budget output wants HMRC's view, add an `it.winter_fuel_recovery` charge instead. I'd keep zeroing for now.
4. **Qualifying weeks:** ignore them. Use the benefit state in the simulated week, as for everything else.
5. **Results:** fill `AdditionalScottishBenefits` (WHP, PAWHP, CWHP) and add a summary line per payment to the output tables (costs and caseloads), so they can be checked against SSS expenditure and caseload statistics. (I haven't looked those up.)

## 5. Suggested order of work

1. Parameters only: update 2026/27 and 2027/28 PAWHP amounts (£211.15/£316.70 and the £105.55/£158.35 sharing rates) and WHP £62.
2. Rewrite `calc_winter_fuel!` with the sharing rules and move it after means-tested benefits. Add unit tests from the mygov.scot amount table.
3. CWHP: needs disability rate bands. Do it with the planned disability-code revision.
4. WHP: needs UC/legacy intermediate flags.
5. HEP: small and independent. Do it first if the Scottish budget announces one.
6. Validation against SSS caseloads and expenditure.
