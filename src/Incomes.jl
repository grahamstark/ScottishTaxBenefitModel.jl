module Incomes

using ..EnumeratedArrays
using ..Utils: pretty, md_format
#=
A single income enum to replace both `Definitions.Incomes_Type` (person data,
96 members) and `STBIncomes.Incomes` (results, 91 members). See
~/julia/claude/incomes-design.md for the reasoning and the open decisions,
and ~/julia/claude/incomes-crosswalk.csv for old name => new name.

Conventions:
* Names: the benefit's current official name (Scottish name for Scottish
  benefits); acronym prefixes only for benefits with components (dla_, pip_,
  adp_, cdp_, jsa_, esa_); everything else spelled out. Deductions are named
  for what's paid (`employee_pension_contributions`).
* UK and Scottish versions of a benefit always get separate members
  (PIP/ADP, DLA/CDP, AA/PADP, CA/CSP), even where the FRS doesn't yet
  distinguish them, so the model could be run for the whole UK. The one
  exception is `winter_heating_payment` (see below).
* The integer values are group labels only (100s earnings, 2000s UK
  non-means-tested, 4000s Scottish, ...). They are NOT FRS codes: the FRS
  mapping is the explicit `FRS_BENEFIT_MAP` / `FRS_ACCOUNT_MAP` tables below.
  Storage in an EnumeratedArray follows declaration order, so the values
  don't matter for indexing.
* Groupings (benefits, means-tested, ...) will be explicit Sets, never ranges
  over declaration order.
=#

export Income, FRS_BENEFIT_MAP, FRS_BENEFITS_IGNORED, FRS_ACCOUNT_MAP,
    FRS_LUMP_SUM_PAYMENTS, lump_sum_payments_per_year,
    SCOTTISH_EQUIVALENTS, income_col,
    wages, self_employment_income, odd_jobs, self_employment_losses, work_expenses, avcs, other_deductions,
    employee_pension_contributions, employer_pension_contributions,
    trade_union_subscriptions, friendly_society_subscriptions,
    health_insurance_premiums, care_insurance_premiums, loan_repayments,
    student_loan_repayments, maintenance_paid, private_pensions, national_savings,
    bank_interest, dividends, isa_income, bond_and_gilt_interest,
    other_investment_income, property_income, royalties, other_income,
    maintenance_received, foster_care_payments, education_allowances, student_grants,
    student_loans, free_school_meals, trade_union_sick_and_strike_pay,
    friendly_society_benefits, private_sickness_scheme, accident_insurance,
    hospital_savings_scheme, unemployment_insurance, permanent_health_insurance,
    other_sickness_insurance, critical_illness_cover, income_tax, national_insurance,
    local_taxes, other_tax, benefit_third_party_deductions, benefit_loan_repayments,
    benefit_advances, local_welfare_assistance, child_benefit, state_pension,
    bereavement_support_payment, widows_payment, armed_forces_compensation_scheme,
    war_widows_pension, severe_disability_allowance, attendance_allowance,
    carers_allowance, industrial_injuries_disablement_benefit, incapacity_benefit,
    dla_care, dla_mobility, pip_daily_living, pip_mobility, maternity_allowance,
    guardians_allowance, winter_heating_payment, jsa_contributory, esa_contributory,
    other_state_benefits, training_allowances, maternity_grant, funeral_payment,
    troubles_disablement_payment, cost_of_living_payment, universal_credit,
    working_tax_credit, child_tax_credit, income_support, pension_credit,
    savings_credit, jsa_income_based, esa_income_related, housing_benefit,
    council_tax_reduction, discretionary_housing_payment, scottish_child_payment,
    adp_daily_living, adp_mobility, cdp_care, cdp_mobility,
    pension_age_disability_payment, carer_support_payment, carers_allowance_supplement,
    child_winter_heating_payment, job_start_payment, school_clothing_grant,
    other_scottish_benefits, basic_income, other_benefits


@enum Income begin
    # --- earnings (adult/job records) -----------------------------------------
    wages = 100                         # adult.INEARNS (or HBAI)
    self_employment_income = 101        # adult.INCSEO2 (or HBAI)
    odd_jobs = 102                      # oddjob.OJAMT (monthly → weekly)
    self_employment_losses = 103        # job.PROFIT1 where PROFIT2 == 2; stored as a positive amount

    # --- deductions from income -------------------------------------------------
    work_expenses = 150
    avcs = 151                          # additional voluntary pension contributions
    other_deductions = 152
    employee_pension_contributions = 153  # penprov
    employer_pension_contributions = 154  # penprov, or imputed (Pensions.jl)
    trade_union_subscriptions = 155
    friendly_society_subscriptions = 156
    health_insurance_premiums = 157
    care_insurance_premiums = 158
    loan_repayments = 159
    student_loan_repayments = 160
    maintenance_paid = 161              # maint / adult.ALIMNY etc.

    # --- pensions ---------------------------------------------------------------
    private_pensions = 200              # pension record

    # --- investment income (accounts record; see FRS_ACCOUNT_MAP) ----------------
    national_savings = 300
    bank_interest = 301
    dividends = 302                     # stocks & shares
    isa_income = 303
    bond_and_gilt_interest = 304
    other_investment_income = 305
    property_income = 306               # adult.ROYYR1 (negative if loss)
    royalties = 307                     # adult.ROYYR2

    # --- other private income -----------------------------------------------------
    other_income = 400                  # adult.ROYYR3, ROYYR4; child.CHRINC
    maintenance_received = 401
    foster_care_payments = 402          # adult.ALLPD3
    education_allowances = 403          # not populated yet; to be modelled
    student_grants = 404                # not populated yet; to be modelled
    student_loans = 405                 # not populated yet; to be modelled
    free_school_meals = 406             # child record
    trade_union_sick_and_strike_pay = 420  # benefits 31
    friendly_society_benefits = 421        # benefits 32
    private_sickness_scheme = 422          # benefits 33
    accident_insurance = 423               # benefits 34
    hospital_savings_scheme = 424          # benefits 35
    unemployment_insurance = 425           # benefits 61
    permanent_health_insurance = 426       # benefits 81
    other_sickness_insurance = 427         # benefits 82
    critical_illness_cover = 428           # benefits 83

    # --- taxes --------------------------------------------------------------------
    income_tax = 1000
    national_insurance = 1001
    local_taxes = 1002
    other_tax = 1003                    # hypothetical

    # --- benefit deductions, loans and advances (recorded for takeup modelling) ---
    benefit_third_party_deductions = 1100  # benefits 65, 66, 110
    benefit_loan_repayments = 1101         # benefits 69, 70, 111
    benefit_advances = 1102                # benefits 98 (DWP loans incl. UC advances)
    local_welfare_assistance = 1103        # benefits 99 (LA / Scottish Welfare Fund loans & grants)

    # --- UK non-means-tested benefits ------------------------------------------------
    child_benefit = 2000                # 3
    state_pension = 2001                # 5
    bereavement_support_payment = 2002          # 6 (BSP / Widowed Parent's Allowance)
    widows_payment = 2003               # 60 — calculated; no FRS records after 2017 (why?)
    armed_forces_compensation_scheme = 2004  # 8
    war_widows_pension = 2005           # 9
    severe_disability_allowance = 2006  # 10
    attendance_allowance = 2007         # 12
    carers_allowance = 2008             # 13
    industrial_injuries_disablement_benefit = 2009  # 15
    incapacity_benefit = 2010           # 17 — FRS to 2021
    dla_care = 2011                     # 1
    dla_mobility = 2012                 # 2
    pip_daily_living = 2013             # 96
    pip_mobility = 2014                 # 97
    maternity_allowance = 2015          # 21
    guardians_allowance = 2016          # 37
    winter_heating_payment = 2017       # 62. One slot for UK Winter Fuel Payment and Scottish
                                        # Pension Age Winter Heating Payment (2025–), since both
                                        # may be extended beyond pensioners.
    jsa_contributory = 2018             # 14, split on jsa_type
    esa_contributory = 2019             # 16, split on esa_type
    other_state_benefits = 2020         # 30
    training_allowances = 2021          # 36
    maternity_grant = 2022              # 22 (Sure Start / Best Start; FRS doesn't separate)
    funeral_payment = 2023              # 24 (UK / Scottish Funeral Support; FRS doesn't separate)
    troubles_disablement_payment = 2024 # 116 (NI only)
    cost_of_living_payment = 2025       # 124, 125, 126: the 2022–24 one-offs (lump sums, see
                                        # FRS_LUMP_SUM_PAYMENTS). In the model: rough estimates of
                                        # whatever cost-of-living help UK/Scottish govts announce.

    # --- UK means-tested benefits ----------------------------------------------------
    universal_credit = 3000             # 95
    working_tax_credit = 3001           # 90, 92 (lump sum)
    child_tax_credit = 3002             # 91, 93 (lump sum)
    income_support = 3003               # 19
    pension_credit = 3004               # 4
    savings_credit = 3005               # calculated only (FRS merges into PC)
    jsa_income_based = 3006             # 14, split on jsa_type
    esa_income_related = 3007           # 16, split on esa_type
    housing_benefit = 3008              # 94, 78 (extended HB, to 2020)
    council_tax_reduction = 3009        # calculated only (CTR.jl)
    discretionary_housing_payment = 3010 # calculated only

    # --- Scottish benefits -------------------------------------------------------
    scottish_child_payment = 4000       # 112
    adp_daily_living = 4001             # 117  (replaces pip_daily_living)
    adp_mobility = 4002                 # 118  (replaces pip_mobility)
    cdp_care = 4003                     # 121  (replaces dla_care for children)
    cdp_mobility = 4004                 # 122  (replaces dla_mobility for children)
    pension_age_disability_payment = 4005  # no FRS code to 2024/25 (replaces attendance_allowance)
    carer_support_payment = 4006        # no FRS code to 2024/25 (replaces carers_allowance)
    carers_allowance_supplement = 4007  # no FRS code
    child_winter_heating_payment = 4008 # 63
    job_start_payment = 4009            # 115
    school_clothing_grant = 4010        # 123 (also Welsh PDG / uniform grants)
    other_scottish_benefits = 4011      # hypothetical

    # --- hypothetical / catch-all -------------------------------------------------
    basic_income = 6000
    other_benefits = 6001
end

"""
Column name in the built model datasets, e.g. `income_col(wages) == :income_wages`.
"""
income_col( i :: Income ) :: Symbol = Symbol( "income_", i )

"""
FRS `benefits.BENEFIT` code => model income. Checked against the dictionaries
database for 2018–2024 by ~/julia/claude/scripts/check_incomes.jl. JSA (14)
and ESA (16) map to the contributory member here; the data-creation code
splits them using `jsa_type`/`esa_type`.
"""
const FRS_BENEFIT_MAP = Dict{Int,Income}(
    1 => dla_care, 2 => dla_mobility, 3 => child_benefit, 4 => pension_credit,
    5 => state_pension, 6 => bereavement_support_payment,
    8 => armed_forces_compensation_scheme, 9 => war_widows_pension,
    10 => severe_disability_allowance, 12 => attendance_allowance,
    13 => carers_allowance, 14 => jsa_contributory,
    15 => industrial_injuries_disablement_benefit,
    16 => esa_contributory, 17 => incapacity_benefit,
    19 => income_support, 21 => maternity_allowance,
    22 => maternity_grant, 24 => funeral_payment,
    30 => other_state_benefits, 31 => trade_union_sick_and_strike_pay,
    32 => friendly_society_benefits, 33 => private_sickness_scheme,
    34 => accident_insurance, 35 => hospital_savings_scheme,
    36 => training_allowances, 37 => guardians_allowance,
    60 => widows_payment, 61 => unemployment_insurance,
    62 => winter_heating_payment, 63 => child_winter_heating_payment,
    65 => benefit_third_party_deductions, 66 => benefit_third_party_deductions,
    69 => benefit_loan_repayments, 70 => benefit_loan_repayments,
    78 => housing_benefit,
    81 => permanent_health_insurance, 82 => other_sickness_insurance,
    83 => critical_illness_cover,
    90 => working_tax_credit, 91 => child_tax_credit,
    92 => working_tax_credit, 93 => child_tax_credit,
    94 => housing_benefit, 95 => universal_credit,
    96 => pip_daily_living, 97 => pip_mobility,
    98 => benefit_advances, 99 => local_welfare_assistance,
    110 => benefit_third_party_deductions, 111 => benefit_loan_repayments,
    112 => scottish_child_payment, 115 => job_start_payment,
    116 => troubles_disablement_payment,
    117 => adp_daily_living, 118 => adp_mobility,
    121 => cdp_care, 122 => cdp_mobility,
    123 => school_clothing_grant,
    124 => cost_of_living_payment, 125 => cost_of_living_payment,
    126 => cost_of_living_payment )

"""
FRS benefit codes whose `benamt` is a single lump-sum payment, not a weekly
amount => the number of such payments in a year, by FRS data year. The
weekly equivalent is `benamt * payments / 52`. Years not listed: 1.

Cost of Living Payments (gov.uk/guidance/cost-of-living-payment):
* 124 means-tested: 2 instalments in 2022/23 (£326, £324), 3 in 2023/24
  (£301, £300, £299). One record per person, holding one instalment.
  None after Feb 2024; FRS 2024/25 records (if any) are taken to be the
  2023/24 scheme.
* 125 disability (£150) and 126 pensioner (£150/£300, paid with WFP): once a year.
"""
const FRS_LUMP_SUM_PAYMENTS = Dict{Int,Dict{Int,Int}}(
    124 => Dict( 2022 => 2, 2023 => 3, 2024 => 3 ),
    125 => Dict{Int,Int}(),
    126 => Dict{Int,Int}() )

lump_sum_payments_per_year( code :: Integer, year :: Integer ) :: Int =
    get( get( FRS_LUMP_SUM_PAYMENTS, code, Dict{Int,Int}() ), year, 1 )

"""
UK benefit => its Scottish replacement, for FRS receipts by people living in
Scotland. The FRS (to 2024/25) has no codes for PADP or CSP, so Scots
getting them are recorded as AA (12) and CA (13). The data-creation code
applies this after `FRS_BENEFIT_MAP` for Scottish households, in every data
year (the model simulates the current Scottish system throughout).
AA and CA remain in the enum for rUK/whole-UK runs.
"""
const SCOTTISH_EQUIVALENTS = Dict{Income,Income}(
  pip_daily_living => adp_daily_living, 
  pip_mobility => adp_mobility,
  dla_care => cdp_care,
  dla_mobility => cdp_mobility,
  attendance_allowance => pension_age_disability_payment,
  carers_allowance => carer_support_payment )

"""
FRS benefit codes deliberately not treated as income (2018–2024).
"""
const FRS_BENEFITS_IGNORED = Dict{Int,String}(
    46 => "receipt in last 6 months: in-work credit (to 2015)",
    47 => "receipt in last 6 months: return to work credit (to 2015)",
    102 => "Future: Pension Credit (to 2019)",
    103 => "Future: Universal Credit (to 2019)",
    104 => "Future: Housing Benefit (to 2019)",
    105 => "Future: Working Tax Credit (to 2019)",
    106 => "Future: Child Tax Credit (to 2019)",
    107 => "Future: Income Support (to 2019)",
    108 => "Future: Jobseeker's Allowance (to 2019)",
    109 => "Future: ESA (to 2019)",
    113 => "repayment of UC advance, admin data (2020 only)",
    114 => "payment of UC advance, admin data (2020 only)" )

"""
FRS `accounts.ACCOUNT` code => investment income type. National savings are
handled separately (via NSAMT) as at present. Mirrors map_investment_income!
in frs_hbai_creation_libs.jl, but as data. PEP (9) is not mapped at present —
the current code would hit `@assert false`.
"""
const FRS_ACCOUNT_MAP = Dict{Int,Income}(
    1 => bank_interest, 2 => bank_interest, 3 => bank_interest, 27 => bank_interest,
    5 => other_investment_income, 7 => other_investment_income,
    13 => other_investment_income, 14 => other_investment_income,
    15 => other_investment_income, 19 => other_investment_income,
    22 => other_investment_income, 23 => other_investment_income,
    28 => other_investment_income, 29 => other_investment_income,
    30 => other_investment_income, 31 => other_investment_income,
    32 => other_investment_income,
    6 => bond_and_gilt_interest, 18 => bond_and_gilt_interest,
    25 => bond_and_gilt_interest, 26 => bond_and_gilt_interest,
    8 => dividends, 24 => dividends,
    21 => isa_income,
    10 => national_savings, 11 => national_savings, 12 => national_savings,
    16 => national_savings, 17 => national_savings )

# =============================================================================
# Groupings
#
# Every member is in exactly ONE of the six base groups (checked by
# test/incomes_tests.jl), so a newly added member that nobody classifies
# fails a test instead of silently dropping out of the totals. The groups
# the model uses are built from these.
#
# First version: reproduces the old STBIncomes groupings member-for-member
# (after renaming), so swapping enums changes no results. Places where the
# old membership looks accidental are marked REVIEW; members new to the
# enum are marked NEW. See ~/julia/claude/scripts/compare_groupings.jl.
# =============================================================================

export IncomeSet,
    PRIVATE_INCOMES, DEDUCTIONS, MEMO_ITEMS, TAXES, BENEFIT_ADJUSTMENTS, BENEFITS,
    BASE_GROUPS,
    INCOME_TAXES, MEANS_TESTED_BENS, NON_MEANS_TESTED_BENS, LEGACY_MTBS,
    SCOTTISH_BENEFITS, SICKNESS_ILLNESS, ALL_INCOMES, DIRECT_TAXES_AND_DEDUCTIONS,
    HBAI_INCOMES, HBAI_DEDUCTIONS

const IncomeSet = Set{Income}

# --- base groups -------------------------------------------------------------

"""
Income from sources other than the state: earnings, pensions, investments,
private insurance. Part of net income.
"""
const PRIVATE_INCOMES = IncomeSet([
    wages, self_employment_income, odd_jobs,
    private_pensions,
    national_savings, bank_interest, dividends, isa_income, bond_and_gilt_interest,
    other_investment_income, property_income, royalties,
    other_income, maintenance_received,
    trade_union_sick_and_strike_pay, private_sickness_scheme, accident_insurance,
    hospital_savings_scheme, unemployment_insurance, permanent_health_insurance,
    other_sickness_insurance, critical_illness_cover ])

"""
Deducted from gross income to get net income.
"""
const DEDUCTIONS = IncomeSet([
    work_expenses, avcs, other_deductions, employee_pension_contributions,
    trade_union_subscriptions, friendly_society_subscriptions,
    health_insurance_premiums, loan_repayments, maintenance_paid ])

"""
Recorded but counted neither as income nor as a deduction.
"""
const MEMO_ITEMS = IncomeSet([
    employer_pension_contributions,  # wages are already net of these
    self_employment_losses,          # recorded, never used by the model at present. HBAI
                                     # counts SE losses as negative income
    care_insurance_premiums,         # not deducted (nor by HBAI)
    student_loan_repayments ])       # not deducted, as in the old net income; in HBAI_DEDUCTIONS

"""
Direct taxes, including local taxes.
"""
const TAXES = IncomeSet([
    income_tax, national_insurance, local_taxes, other_tax ])

"""
Deductions from, loans against and advances of benefits. Recorded for takeup
modelling; not income.
"""
const BENEFIT_ADJUSTMENTS = IncomeSet([
    benefit_third_party_deductions,
    benefit_loan_repayments,
    benefit_advances ])             # NEW

"""
State (and state-like) benefits and payments. Part of net income; the
basis of NET_COST.
"""
const BENEFITS = IncomeSet([
    # UK non-means-tested
    child_benefit, state_pension, bereavement_support_payment, widows_payment,
    armed_forces_compensation_scheme, war_widows_pension, severe_disability_allowance,
    attendance_allowance, carers_allowance, industrial_injuries_disablement_benefit,
    incapacity_benefit, dla_care, dla_mobility, pip_daily_living, pip_mobility,
    maternity_allowance, guardians_allowance, winter_heating_payment,
    jsa_contributory, esa_contributory, other_state_benefits, training_allowances,
    maternity_grant, funeral_payment,
    troubles_disablement_payment,   # NEW
    cost_of_living_payment,         # NEW
    # UK means-tested
    universal_credit, working_tax_credit, child_tax_credit, income_support,
    pension_credit, savings_credit, jsa_income_based, esa_income_related,
    housing_benefit, council_tax_reduction, discretionary_housing_payment,
    local_welfare_assistance,       # NEW: Scottish Welfare Fund / council welfare schemes (rent
                                    # deposits etc.). NB the FRS amount is a lump sum, NOT £pw, and
                                    # there may be several a year; the model zeroes it before calculating
    # Scottish
    scottish_child_payment, adp_daily_living, adp_mobility, cdp_care, cdp_mobility,
    pension_age_disability_payment, carer_support_payment, carers_allowance_supplement,
    child_winter_heating_payment,   # NEW
    job_start_payment,              # NEW
    school_clothing_grant,          # NEW
    other_scottish_benefits,
    # not strictly state benefits, but counted as such (most not yet set or
    # modelled; to be modelled)
    education_allowances, foster_care_payments, free_school_meals, student_grants,
    friendly_society_benefits, student_loans,
    # hypothetical / catch-all
    basic_income, other_benefits ])

"""
The base groups: every `Income` is in exactly one.
"""
const BASE_GROUPS = (; PRIVATE_INCOMES, DEDUCTIONS, MEMO_ITEMS, TAXES,
                       BENEFIT_ADJUSTMENTS, BENEFITS)

# --- groups used by the model ------------------------------------------------

"""
Income tax and NI (and hypothetical other taxes); local taxes are separate.
"""
const INCOME_TAXES = IncomeSet([income_tax, national_insurance, other_tax])

const MEANS_TESTED_BENS = IncomeSet([
    universal_credit, working_tax_credit, child_tax_credit, income_support,
    pension_credit, savings_credit, jsa_income_based, esa_income_related,
    housing_benefit, council_tax_reduction, discretionary_housing_payment,
    scottish_child_payment, free_school_meals,
    local_welfare_assistance,       # NEW: for people on low incomes
    job_start_payment,              # NEW: eligibility via qualifying benefits
    school_clothing_grant ])        # NEW: means-tested by councils

const NON_MEANS_TESTED_BENS = setdiff(BENEFITS, MEANS_TESTED_BENS)

"""
The pre-UC means-tested benefits (UC replaces all but pension credit and
HB for pensioners).
"""
const LEGACY_MTBS = IncomeSet([
    working_tax_credit, child_tax_credit, income_support, pension_credit,
    savings_credit, jsa_income_based, esa_income_related, housing_benefit ])

const SCOTTISH_BENEFITS = IncomeSet([
    scottish_child_payment, adp_daily_living, adp_mobility, cdp_care, cdp_mobility,
    pension_age_disability_payment, carer_support_payment, carers_allowance_supplement,
    discretionary_housing_payment,
    child_winter_heating_payment,   # NEW
    job_start_payment,              # NEW
    school_clothing_grant ])        # NEW

"""
Sickness, disability and caring benefits (carers' benefits are included
deliberately).
"""
const SICKNESS_ILLNESS = IncomeSet([
    severe_disability_allowance, attendance_allowance,
    carers_allowance,
    industrial_injuries_disablement_benefit, incapacity_benefit,
    pip_daily_living, pip_mobility, dla_care, dla_mobility,
    esa_contributory, esa_income_related,   # CHANGED: not in the old grouping
    # child_winter_heating_payment deliberately not included (a heating payment)
    adp_daily_living, adp_mobility, cdp_care, cdp_mobility,
    pension_age_disability_payment,
    carer_support_payment, carers_allowance_supplement ])

"""
Gross income: net income is `ALL_INCOMES` minus `DIRECT_TAXES_AND_DEDUCTIONS`.
"""
const ALL_INCOMES = union(PRIVATE_INCOMES, BENEFITS)

const DIRECT_TAXES_AND_DEDUCTIONS = union(TAXES, DEDUCTIONS)

# --- HBAI-style net income -----------------------------------------------------
#
# As close as we can get to the DWP Households Below Average Income definition
# (HBAI Quality and Methodology Information Report FYE 2024, "Income
# Definition"). Kept separate from ALL_INCOMES/DIRECT_TAXES_AND_DEDUCTIONS so
# the model's existing net income (and its tests) don't change.
#
#   HBAI net income = isum( incomes, HBAI_INCOMES; deducted = HBAI_DEDUCTIONS )

"""
HBAI income: earnings, self-employment, dividends, all benefits and tax
credits, pensions, investment income, maintenance received, educational
grants and student loans, and some income in kind (free school meals). Also
private benefits and miscellaneous income (HBAI components espribhh and
esmischh). At present this is the same set as `ALL_INCOMES`.
Council tax: HBAI deducts council tax net of CTR. Here CTR is income and the
gross `local_taxes` is deducted, which comes to the same thing.
"""
const HBAI_INCOMES = union(PRIVATE_INCOMES, BENEFITS)   # CHECK: foster_care_payments in HBAI?

"""
HBAI deductions: income tax, NI, council tax, pension contributions
(including AVCs), maintenance and child support paid, student loan
repayments. Unlike `DEDUCTIONS`, it doesn't take off work expenses, union
and friendly society subscriptions, health insurance or other loan
repayments. Not yet covered: HBAI also deducts parental contributions to
students living away from home, which has no `Income` member.
"""
const HBAI_DEDUCTIONS = union(TAXES, IncomeSet([
    employee_pension_contributions, avcs,
    maintenance_paid,
    student_loan_repayments ]))


# =============================================================================
# Model API: what the calculations use (replaces STBIncomes).
# =============================================================================

export IncomesArray, make_a, COPIED_FROM_DATA, INC_ARRAY_SIZE, IncludedItems, NET_COST,
    isum, any_positive, iname, inctostr, isettostr, non_zeros

"""
A person's (or benefit unit's) incomes: one value for every `Income`, e.g.
`a[wages]`, `a.wages`. `make_a(Float64)` gives an all-zero one.
"""
const IncomesArray{T} = EnumeratedArray{Income,T}
make_a( T :: Type ) :: IncomesArray{T} = IncomesArray{T}()
const INC_ARRAY_SIZE = length( instances( Income ))

"""
A list of incomes to add up and, optionally, a list to take off, e.g. for
a means test's definition of income.
"""
struct IncludedItems
    included :: IncomeSet
    deducted :: Union{Nothing,IncomeSet}
end
IncludedItems( included :: Union{AbstractVector,AbstractSet}, deducted :: AbstractVector ) =
    IncludedItems( IncomeSet( included ), IncomeSet( deducted ))

"""
Sum of `a` over `included`, less the sum over `deducted`. `a` is anything
indexed by `Income` (an IncomesArray, or a Dict with every member present).
"""
function isum( a, included; deducted = nothing )
    s = zero( eltype( a isa AbstractDict ? values( a ) : a ))
    for i in included
        s += a[i]
    end
    if ! isnothing( deducted )
        for i in deducted
            s -= a[i]
        end
    end
    return s
end
isum( a, which :: IncludedItems ) = isum( a, which.included; deducted = which.deducted )

any_positive( a, which ) :: Bool = any( a[i] > 0 for i in which )

"Name for tables and labels, e.g. `Pip Daily Living`."
iname( i :: Income ) :: String = pretty( i )

"""
Markdown table of the non-zero incomes.
"""
function inctostr( incs :: AbstractVector; round_inc :: Bool = true ) :: String
    s = """
    |            |              |
    |:-----------|-------------:|
    """
    for i in instances( Income )
        if incs[i] != 0
            m = round_inc ? md_format( incs[i] ) : "$(incs[i])"
            s *= "|**$(iname(i))**|$m|\n"
        end
    end
    return s * "\n"
end

non_zeros( incs :: AbstractVector ) :: Vector{Tuple} =
    Tuple[( iname(i), incs[i] ) for i in instances( Income ) if incs[i] != 0]

isettostr( iset ) :: String = join( ( iname(i) * "\n" for i in iset ))

# --- income definitions for taxes and benefits ---------------------------------
# Translated mechanically from STBIncomes (old name => new via
# ~/julia/claude/incomes-crosswalk.csv), comments and FIXMEs kept, so the
# memberships are the old ones; see test/income_enum_tests.jl.

"""
Incomes copied from the data into the results before any calculation
(`Results.map_incomes`); everything else starts at zero and is calculated.
Exactly the members the old map_incomes copied. Members new to the model's
enum (job_start_payment, school_clothing_grant, child_winter_heating_payment,
troubles_disablement_payment, cost_of_living_payment, local_welfare_assistance,
self_employment_losses, ...) are deliberately not here yet, so results match
the old model. REVIEW: pass some of them through?
"""
const COPIED_FROM_DATA = IncomeSet([
    wages, self_employment_income, odd_jobs, private_pensions, national_savings,
    bank_interest, dividends, isa_income, property_income, royalties,
    bond_and_gilt_interest, other_investment_income, other_income,
    maintenance_received, private_sickness_scheme, accident_insurance,
    hospital_savings_scheme, unemployment_insurance, permanent_health_insurance,
    other_sickness_insurance, critical_illness_cover, trade_union_sick_and_strike_pay,
    # deductions
    health_insurance_premiums, maintenance_paid, trade_union_subscriptions,
    friendly_society_subscriptions, work_expenses, avcs, other_deductions,
    loan_repayments, employee_pension_contributions, employer_pension_contributions,
    benefit_loan_repayments, student_loan_repayments,
    # benefits the model doesn't calculate
    other_benefits, student_grants, student_loans, free_school_meals,
    armed_forces_compensation_scheme, war_widows_pension, severe_disability_allowance,
    attendance_allowance, foster_care_payments, maternity_grant, funeral_payment,
    other_state_benefits, friendly_society_benefits, training_allowances ])

const NET_COST = IncludedItems(
    BENEFITS, [income_tax, national_insurance, local_taxes, other_tax] )

export LEGACY_MT_INCOME
export GROSS_INCOME
export LEGACY_HB_INCOME
export LEGACY_PC_INCOME
export LEGACY_SAVINGS_CREDIT_INCOME
export DIVIDEND_INCOME
export EXEMPT_INCOME
export ALL_TAXABLE_INCOME
export NON_SAVINGS_INCOME
export SAVINGS_INCOME
export PROPERTY_INCOME
export DEFAULT_PASSPORTED_BENS
export UC_OTHER_INCOME
export UC_EARNED_INCOME 
export EMPTY_INCOME_SET

const SAVINGS_INCOME = IncomeSet([bank_interest, bond_and_gilt_interest,other_investment_income])
const EMPTY_INCOME_SET = IncomeSet([])
const PROPERTY_INCOME = EMPTY_INCOME_SET

#= 
TODO check this carefully against WTC,PC and IS chapters
note this doesn't include wages and TaxBenefitSystem
which are handled in the `calc_incomes` function.   
poss. have 2nd complete version for WTC/CTC
=#
const UC_EARNED_INCOME = IncludedItems(
    [   
        wages
        # se treated seperately
    ],
    [
        income_tax,
        national_insurance,
        employee_pension_contributions # !! NOTE THIS IS NOT GROSSED UP, see: CPAG 118
        ## ? student loan repayments?
    ]
)

export 
    LEGACY_CAP_BENEFITS,
    UC_CAP_BENEFITS,
    BEN_CAP_EXEMPTION_BENEFITS

const COMMON_CAP_BENEFITS = IncomeSet([
    esa_contributory,
    jsa_contributory,
    widows_payment,
    maternity_allowance,
    incapacity_benefit,
    child_benefit,
    severe_disability_allowance
])

const UC_CAP_BENEFITS = IncomeSet(union([universal_credit], COMMON_CAP_BENEFITS ))

const LEGACY_CAP_BENEFITS = IncomeSet(union(
    [housing_benefit,
        child_tax_credit,
        esa_income_related,
        jsa_income_based,
        income_support], 
        COMMON_CAP_BENEFITS
))

# see CPAG 2024/5 p1131
# Written out rather than built from SICKNESS_ILLNESS, which now includes ESA:
# these are the old STBIncomes UK_SICKNESS_ILLNESS + SCOTTISH_SICKNESS_BENEFITS.
const BEN_CAP_EXEMPTION_BENEFITS = IncomeSet([
    severe_disability_allowance, attendance_allowance, carers_allowance,
    industrial_injuries_disablement_benefit, incapacity_benefit,
    pip_daily_living, pip_mobility, dla_care, dla_mobility,
    carers_allowance_supplement, carer_support_payment, cdp_care, cdp_mobility,
    pension_age_disability_payment, adp_daily_living, adp_mobility,
    war_widows_pension ])

# FIXME check these lists again very carefully indeed.
# FIXME the CPAG guide describes a very convoluted way
# of calculating, which requires 2 lists of earned and unearned income
# I think that's important just for 
const UC_OTHER_INCOME = IncomeSet([   
        # wages,
        # self_employment_income, # counts, but see minimum level of earnings regs 19/20 p119
        other_income,
        carers_allowance,
        maintenance_received, # FIXME THERE IS A 15 DISREGARD SEE PP 438
        education_allowances,
        foster_care_payments,
        state_pension,
        private_pensions,
        bereavement_support_payment,
        war_widows_pension,
        jsa_contributory, ## CONTRIBUTION BASED Only
        esa_contributory,
        industrial_injuries_disablement_benefit,
        incapacity_benefit,
        maternity_allowance,
        maternity_grant,
        funeral_payment,
        other_state_benefits,
        trade_union_sick_and_strike_pay,
        friendly_society_benefits,
        # working_tax_credit,
        private_sickness_scheme,
        accident_insurance,
        hospital_savings_scheme,
        training_allowances,
        guardians_allowance,
        widows_payment,
        unemployment_insurance ])
## FIXME CHECK THIS list
## NOTE wages, se are treated seperately
const LEGACY_MT_INCOME = IncludedItems(
    [
        other_income,
        carers_allowance,
        maintenance_received, # FIXME THERE IS A 15 DISREGARD SEE PP 438
        education_allowances,
        foster_care_payments,
        state_pension,
        private_pensions,
        bereavement_support_payment,
        war_widows_pension,
        esa_contributory,
        jsa_contributory, ## CONTRIBUTION BASED Only
        industrial_injuries_disablement_benefit,
        incapacity_benefit,
        maternity_allowance,
        maternity_grant,
        funeral_payment,
        other_state_benefits,
        trade_union_sick_and_strike_pay,
        friendly_society_benefits,
        working_tax_credit ,
        private_sickness_scheme,
        accident_insurance,
        hospital_savings_scheme,
        training_allowances,
        guardians_allowance,
        widows_payment,
        unemployment_insurance 
    ],
    [
        student_loan_repayments,
        maintenance_paid
    ]
)

const GROSS_INCOME = IncludedItems(
    [
        wages,
        self_employment_income,
        odd_jobs,
        private_pensions,
        national_savings,
        bank_interest,
        dividends,
        isa_income,
        property_income,
        royalties,
        bond_and_gilt_interest,
        other_investment_income,
        other_income,
        maintenance_received,
        private_sickness_scheme,
        accident_insurance,
        hospital_savings_scheme,
        unemployment_insurance,
        permanent_health_insurance,
        other_sickness_insurance,
        critical_illness_cover,
        trade_union_sick_and_strike_pay
    ],
    [
        health_insurance_premiums,
        maintenance_paid,
        trade_union_subscriptions,
        friendly_society_subscriptions,
        work_expenses,
        avcs,
        other_deductions,
        loan_repayments,
        employee_pension_contributions,
        employer_pension_contributions
    ]
)

const LEGACY_HB_INCOME = union( LEGACY_MT_INCOME.included, 
    # since these are passported this should only
    # ever matter if we have a 'passporting' switch
    # and it's turned off, but anyway ....       
    [
    income_support,
    jsa_contributory,
    jsa_income_based,
    esa_income_related,
    esa_contributory,
    child_tax_credit ] )

const LEGACY_PC_INCOME = IncomeSet(setdiff(LEGACY_MT_INCOME.included, [working_tax_credit] ))

const LEGACY_SAVINGS_CREDIT_INCOME = IncomeSet(setdiff( LEGACY_MT_INCOME.included,
    [ working_tax_credit,
    incapacity_benefit,
    esa_contributory,
    # TODO CHECK BOTH?
    jsa_contributory,
    maternity_allowance,
    maintenance_received ]))

const DIVIDEND_INCOME = IncomeSet([ dividends ])

const EXEMPT_INCOME = IncomeSet([
    # taxable benefits:
    # https://www.gov.uk/income-tax/taxfree-and-taxable-state-benefits
    adp_daily_living,
    adp_mobility,
    armed_forces_compensation_scheme,
    attendance_allowance,
    child_benefit,
    cdp_care,
    cdp_mobility,
    child_tax_credit,
    esa_contributory,
    council_tax_reduction,
    dla_mobility,
    dla_care,
    free_school_meals,
    funeral_payment,
    guardians_allowance,
    housing_benefit,
    incapacity_benefit, # 1st 24 weeks
    income_support,
    industrial_injuries_disablement_benefit,
    maternity_allowance,
    maternity_grant,
    jsa_income_based,
    other_scottish_benefits,
    pension_age_disability_payment,
    pension_credit,
    permanent_health_insurance,
    pip_daily_living,
    pip_mobility,
    savings_credit,
    severe_disability_allowance,
    scottish_child_payment,
    student_grants,
    student_loans,
    universal_credit,
    war_widows_pension,
    winter_heating_payment,
    working_tax_credit,
    # NEW: members not in STBIncomes, so never taxed by the old model; all tax-free
    child_winter_heating_payment, cost_of_living_payment, job_start_payment,
    local_welfare_assistance, school_clothing_grant, troubles_disablement_payment ])

const ALL_TAXABLE_INCOME = IncomeSet(setdiff( ALL_INCOMES, EXEMPT_INCOME ))
const NON_SAVINGS_INCOME = IncomeSet(setdiff( ALL_TAXABLE_INCOME, DIVIDEND_INCOME, SAVINGS_INCOME ))

const DEFAULT_PASSPORTED_BENS = IncomeSet([
        income_support,
        esa_income_related,
        jsa_income_based,
        pension_credit ])


end # module
