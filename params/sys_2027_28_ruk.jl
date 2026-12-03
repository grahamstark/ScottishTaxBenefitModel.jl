"""
This is the benefit/tax credit/IT/MinWage/NI rates for rUK, excluding NI, 
post November 2026 budget - FY 2027/8

  GOV.UK. ‘Benefit and Pension Rates 2027 to 2028’. Accessed 30 November 2026. https://www.gov.uk/government/publications/benefit-and-pension-rates-2027-to-2028.
  GOV.UK. 'Annex A: Rates and allowances'. Accessed 30 November 2026. https://www.gov.uk/government/publications/budget-2026-overview-of-tax-legislation-and-rates-ootlar/annex-a-rates-and-allowances. 
  GOV.UK, 'Minimum wage rates for 2026'. Accessed 30 November 2026. https://www.gov.uk/government/publications/minimum-wage-rates-for-2026.

  [Others to be added as used.]

"""
function load_sys_2027_28_ruk!( sys :: TaxBenefitSystem{T} ) where T
    sys.name = "rUK System 2027/8"

    # COMMENT: Income tax rates/thresholds not in PDF - carried forward, need confirmation
    sys.it.non_savings_rates = [20.0,40.0,45.0]
    sys.it.non_savings_thresholds = [37_700, 125_140.0]
    sys.it.non_savings_basic_rate = 1 # Changed to 1 for UK, so it matches basic rate
  
    sys.it.savings_rates = [0, 24.0, 44.0, 49.0] # this doesn't change in 26/27 but will change 27/28
    sys.it.savings_thresholds = [5_000.0, 37_700.0, 125_140.0]
    sys.it.savings_basic_rate = 2 # above this counts as higher rate
  
    # FIXME Property Income Tax

    sys.it.dividend_rates = [0.0, 10.75, 35.75, 39.35] # includes 2025 budget changes
    sys.it.dividend_thresholds = [500.0, 37_700.0, 125_140.0] # FIXME this gets the right answers & follows Melville, but the 500 is called 'dividend allowance in HMRC docs'
    sys.it.dividend_basic_rate = 2 # above this counts as higher 
  
    sys.it.personal_allowance   = 12_570.00
    sys.it.personal_allowance_income_limit = 100_000.00
    sys.it.personal_allowance_withdrawal_rate = 50.0
    sys.it.blind_persons_allowance  = 3_250.0  
  
    sys.it.married_couples_allowance = 12_110.0  
    sys.it.mca_minimum     = 4_690.00  
    sys.it.mca_income_maximum   = 40_600.00
    sys.it.mca_credit_rate    = 10.0
    sys.it.mca_withdrawal_rate  = 50.0
    sys.it.marriage_allowance   = 1_260.00  
    sys.it.personal_savings_allowance = 1_000.00
    
    # FIXME
    # sys.it.pensioner_tax_allowance = 13_037.0 # pension below this are not taxed IT
    # sys.it.pensioner_tax_allowance_upper = 13_319.0 # beyond this point pensioner faces normal IT, i.e. 12_570 allowance
  
  # 29/2022 CHECK
  # FIXME better to have it straight from
  # the book with charges per CO2 range
  # and the data being an estimate of CO2 per type
  merge( sys.it.company_car_charge_by_CO2_emissions,
  Dict([ 
    Missing_Fuel_Type=>0.1,
    No_Fuel=>0.1,
    Other=>0.1,
    Dont_know=>0.1,
    Petrol=>0.25,
    Diesel=>0.37,
    Hybrid_use_a_combination_of_petrol_and_electricity=>0.16,
    Electric=>0.02,
    LPG=>0.02,
    Biofuel_eg_E85_fuel=>0.02 ]))

  
  sys.it.fuel_imputation = 30_200.00 

  #
  # TODO CHECK THIS WORKED EXAMPLE 2024/5 system change check
  # 
  sys.it.pension_contrib_basic_amount = 10_000.00
  sys.it.pension_contrib_annual_allowance = 60_000.00
  sys.it.pension_contrib_annual_minimum = 10_000.00
  sys.it.pension_contrib_threshold_income = 260_000.00
  sys.it.pension_contrib_withdrawal_rate = 50.0
 
  # NI
  # FREEPORTS ??? WTF ???
  sys.ni.abolished = false
  sys.ni.primary_class_1_rates = [0.0, 0.0, 8.0, 2.0 ]  # TODO: Is the first one in cases of no income? GKS - above 1st 0 rate you're credited with making NI contributions - makes no difference to a 1 period model.
  sys.ni.primary_class_1_bands = [133.0, 242.0, 967.0, 9999999999999.9]  
  sys.ni.secondary_class_1_rates = [0.0, 15.0, 15.0 ]  
  sys.ni.secondary_class_1_bands = [96.0, 967.0, 99999999999999.9 ] 
  sys.ni.state_pension_age = 66; # TODO I think transition has started to 67 but this is a good approx?
  sys.ni.class_2_threshold = 7_355 
  sys.ni.class_2_rate = 3.8  # TODO is this the class 2 cont rates Below Small Profits Threshold (SPT)?
  sys.ni.class_4_rates = [0.0, 6.0, 2.0 ] 
  sys.ni.class_4_bands = [12_570.0, 50_270.0, 99999999999999.9 ] 
  
  #
  # TODO CHECK APPRENTICE, U21 
  #
  sys.lmt.isa_jsa_esa_abolished = false
  sys.lmt.pen_credit_abolished = false
  ## FIXME we can't turn off pension credit individually here..

  # Premia 
  sys.lmt.premia.family = 20.93 # FIXME this was previously set at 0.0 but with comment (see cpag 21/2 p 330 18.53)
  sys.lmt.premia.family_lone_parent = 22.20 # like above 
  sys.lmt.premia.carer_single = 49.85 
  sys.lmt.premia.carer_couple = 2*49.85
  sys.lmt.premia.disabled_child = 87.42 
  sys.lmt.premia.disability_single = 46.40 
  sys.lmt.premia.disability_couple = 66.25 
  sys.lmt.premia.enhanced_disability_child = 35.18
  sys.lmt.premia.enhanced_disability_single = 22.75  
  sys.lmt.premia.enhanced_disability_couple = 32.50
  sys.lmt.premia.severe_disability_single = 89.05  
  sys.lmt.premia.severe_disability_couple = 178.10
  sys.lmt.premia.pensioner_is = 222.00 

  # Allowances 
  sys.lmt.allowances.age_18_24 = 78.30  
  sys.lmt.allowances.age_25_and_over = 98.90   
  sys.lmt.allowances.age_18_and_in_work_activity = 98.90 
  sys.lmt.allowances.over_pension_age = 265.90 # TODO: CHECK. two rates exist, depending on whether SPA reached before 2021.
  sys.lmt.allowances.lone_parent = 98.90  
  sys.lmt.allowances.lone_parent_over_pension_age = 265.90 # TODO: CHECK. two rates exist, depending on whether SPA reached before 2021.
  sys.lmt.allowances.couple_both_under_18 = 78.30  
  sys.lmt.allowances.couple_both_over_18 = 155.40  
  sys.lmt.allowances.couple_over_pension_age = 398.20
  sys.lmt.allowances.couple_one_over_18_high = 155.40
  sys.lmt.allowances.couple_one_over_18_med = 98.90
  sys.lmt.allowances.pa_couple_one_over_18_low = 78.30
  sys.lmt.allowances.child = 90.96  
  sys.lmt.allowances.pc_mig_single = 247.30  
  sys.lmt.allowances.pc_mig_couple = 377.40  
  sys.lmt.allowances.pc_child = 72.43  # TODO: CHECK. (subsequent child; first child pre-2017 is 83.91)

  # Income rules 
  sys.lmt.income_rules.permitted_work = 211.50  
  sys.lmt.income_rules.lone_parent_hb = 25.0
  sys.lmt.income_rules.high = 20.0
  sys.lmt.income_rules.low_couple = 10.0
  sys.lmt.income_rules.low_single = 5.0
  sys.lmt.income_rules.hb_additional = 17.10
  sys.lmt.income_rules.childcare_max_1 = 175.0
  sys.lmt.income_rules.childcare_max_2 = 300.0
  sys.lmt.income_rules.incomes  = LEGACY_MT_INCOME
  sys.lmt.income_rules.hb_incomes = LEGACY_HB_INCOME
  sys.lmt.income_rules.pc_incomes = LEGACY_PC_INCOME
  sys.lmt.income_rules.sc_incomes = LEGACY_SAVINGS_CREDIT_INCOME
  sys.lmt.income_rules.capital_min = 6_000.0
  sys.lmt.income_rules.capital_max = 16_000.0
  sys.lmt.income_rules.pc_capital_min = 10_000.0
  sys.lmt.income_rules.pc_capital_max = 99999999999999.9
  sys.lmt.income_rules.pensioner_capital_min = 10_000.0
  sys.lmt.income_rules.pensioner_capital_max = 16_000.0
  # FIXME child capital disregard 5000 what's that?

  sys.lmt.income_rules.capital_tariff = 250
  sys.lmt.income_rules.pensioner_tariff = 500 
  
  # FIXME why do we need a seperate copy of HoursLimits here?
  sys.lmt.hours_limits.lower = 16
  sys.lmt.hours_limits.med = 24
  sys.lmt.hours_limits.higher = 30

  # Savings credit 
  sys.lmt.savings_credit.abolished = false
  sys.lmt.savings_credit.withdrawal_rate = 60.0
  sys.lmt.savings_credit.threshold_single = 216.32  
  sys.lmt.savings_credit.max_single = 18.59   
  sys.lmt.savings_credit.max_couple = 20.80  
  sys.lmt.savings_credit.available_till = Date( 2016, 04, 06 )

  # Child Tax Credit - abolished; values are legacy
  sys.lmt.child_tax_credit.abolished = true
  sys.lmt.child_tax_credit.family = 545.0
  sys.lmt.child_tax_credit.child = 3_455.0
  sys.lmt.child_tax_credit.disability = 4_170.0
  sys.lmt.child_tax_credit.severe_disability = 5_850.0  
  sys.lmt.child_tax_credit.threshold = 19_995.0

  # Working Tax Credit - abolished; values are legacy
  sys.lmt.working_tax_credit.abolished = true
  sys.lmt.working_tax_credit.basic = 2_435.0
  sys.lmt.working_tax_credit.lone_parent = 2_500.0
  sys.lmt.working_tax_credit.couple = 2_500.0
  sys.lmt.working_tax_credit.hours_ge_30 = 1_015.00
  sys.lmt.working_tax_credit.disability = 3_935.00
  sys.lmt.working_tax_credit.severe_disability = 1_705.00
  sys.lmt.working_tax_credit.age_50_plus = 1_365.00 # ?? delete
  sys.lmt.working_tax_credit.age_50_plus_30_hrs = 2_030.00 # ??
  sys.lmt.working_tax_credit.childcare_max_2_plus_children = 300.0 # pw
  sys.lmt.working_tax_credit.childcare_max_1_child = 175.0
  sys.lmt.working_tax_credit.childcare_proportion = 70.0
  sys.lmt.working_tax_credit.taper = 41.0
  sys.lmt.working_tax_credit.threshold = 7_955.0
  sys.lmt.working_tax_credit.non_earnings_minima = 300.0 # FIXME check

  # Housing Benefit 
  sys.lmt.hb.taper = 65.0
  sys.lmt.hb.ndd_deductions = [21.10, 48.50, 66.60, 108.90, 124.05, 136.05] # 26/27: [20.40, 46.85, 64.35, 105.20, 119.85, 131.45]
  sys.lmt.hb.ndd_incomes = [199.0, 290.0, 379.0, 504.0, 629.0, 99999999999999.9]

  sys.lmt.ctr.taper = 20.0 # CHECK SCOTLAND!! 20% is correct
  sys.lmt.ctr.ndd_deductions = [5.35, 10.35, 13.15, 15.95] # FIXME 25/26 rates. First applies to those without remuneration and with less than 273.
  sys.lmt.ctr.ndd_incomes = [273.0, 474.0, 586.0] # FIXME 25/26 rates. TODO: Check post-budget
  # TODO - I've added these in for 25/26. Don't think they are being used in the code.

  # Universal Credit
  sys.uc.abolished = false
  sys.uc.threshold = 2_500.0 ## NOT USED
  sys.uc.age_18_24 = 353.87   
  sys.uc.age_25_and_over = 443.21  

  sys.uc.couple_both_under_25 = 551.11  
  sys.uc.couple_oldest_25_plus = 695.71   

  sys.uc.first_child = 364.20  # NB first_child 364.20 applies only to a first child born before 6/4/2017; otherwise 314.58.
  sys.uc.subsequent_child = 314.58 
  sys.uc.disabled_child_lower = 170.56  
  sys.uc.disabled_child_higher = 532.72  
  # LCWRA: 217.26 (frozen, new claimants from April 2026) vs 441.41 for pre-2026 claimants,
  # severe-conditions-criteria or terminally ill (26/27: 429.80).
  # FIXME Single parameter can't represent this. 217.26 understates for the (majority) protected stock.
  sys.uc.limited_capcacity_for_work_activity = 217.26  
  sys.uc.carer = 216.67  

  sys.uc.ndd = 99.93 

  sys.uc.childcare_max_2_plus_children = 1900.43 # TODO: CHECK. This will change to a per child scheduel in 27/28, but details not yet available.  
  sys.uc.childcare_max_1_child = 1108.58  

  sys.uc.minimum_income_floor_hours = 35*WEEKS_PER_MONTH # CHECK

  sys.uc.work_allowance_w_housing = 442.00
  sys.uc.work_allowance_no_housing = 735.00   
  sys.uc.other_income = UC_OTHER_INCOME
  # sys.uc.earned_income :: IncludedItems = UC_EARNED_INCOME
  sys.uc.capital_min = 6_000.0
  sys.uc.capital_max = 16_000.0
  # £1 *per week* ≆ 4.35 pm FIXME make 4.35 WEEKS_PER_MONTH? 
  sys.uc.capital_tariff = 250.0/4.35
  sys.uc.taper = 55.0
  sys.uc.ctr_taper = 20.0 # CHECK

  sys.age_limits.state_pension_ages = pension_ages()
  sys.age_limits.savings_credit_to_new_state_pension = Date( 2016, 04, 06 )

  sys.hours_limits.lower = 16
  sys.hours_limits.med = 24
  sys.hours_limits.higher = 30

  sys.child_limits.max_children = 9999999 # TODO: CHECK. 2CL abolished.

  # Minimum wage
  sys.minwage.ages = [16,18,21,23]
  sys.minwage.wage_per_hour = [8.31, 11.27, 13.21, 13.21] 

  sys.minwage.apprentice_rate = 8.31  

  # CHECK THESE 3 - fine https://www.gov.uk/housing-benefit/what-youll-get
  sys.hr.maximum_rooms = 4 # FIXME - Don't know what this is.
  sys.hr.rooms_rent_reduction = [14.0,25.0]
  sys.hr.single_room_age = 35 # FIXME - changed from 35. If this is who's expected to have a single room it's anyone above 16.
  # GKS - this is the 'one bedroom shared accomodation' age (which column in tne BRMA table you look up). 35 is correct for this but I'll revisit. 

  # Attendance Allowance 
  sys.nmt_bens.attendance_allowance.abolished = false
  sys.nmt_bens.attendance_allowance.higher = 118.60 
  sys.nmt_bens.attendance_allowance.lower = 79.40  


  # Child Benefit 
  sys.nmt_bens.child_benefit.abolished = false
  sys.nmt_bens.child_benefit.first_child = 28.00  
  sys.nmt_bens.child_benefit.other_children = 18.55 
  sys.nmt_bens.child_benefit.high_income_thresh = 60_000.0
  sys.nmt_bens.child_benefit.withdrawal = 1/200
  sys.nmt_bens.child_benefit.guardians_allowance = 23.75 

  # DLA 
  sys.nmt_bens.dla.abolished = false
  sys.nmt_bens.dla.care_high = 118.60  
  sys.nmt_bens.dla.care_middle = 79.40  
  sys.nmt_bens.dla.care_low = 31.35  
  sys.nmt_bens.dla.mob_high = 82.80  
  sys.nmt_bens.dla.mob_low = 31.35  

  # Carer's Allowance 
  sys.nmt_bens.carers.abolished = false
  sys.nmt_bens.carers.allowance = 89.50 

  # TODO
  sys.nmt_bens.carers.scottish_supplement = 288.60 # TODO: CHECK 2026/27 - NOT USED!!! see scottish bens
  sys.nmt_bens.carers.hours :: Int = 35
  # FIXME check the earnings rules here
  sys.nmt_bens.carers.gainful_employment_min = 212.00 


  # PIP 
  sys.nmt_bens.pip.abolished = false
  sys.nmt_bens.pip.dl_standard = 79.40  
  sys.nmt_bens.pip.dl_enhanced = 118.60  
  sys.nmt_bens.pip.mobility_standard = 31.35  
  sys.nmt_bens.pip.mobility_enhanced = 82.80  
  
  # ESA 
  sys.nmt_bens.esa.abolished = false
  sys.nmt_bens.esa.assessment_u25 = 78.30 
  sys.nmt_bens.esa.assessment_25p = 98.90  
  sys.nmt_bens.esa.main   = 98.90
  sys.nmt_bens.esa.work   = 39.30  
  sys.nmt_bens.esa.support  = 52.10   


  # JSA 
  sys.nmt_bens.jsa.abolished = false
  sys.nmt_bens.jsa.u25 = 78.30  
  sys.nmt_bens.jsa.o24 = 98.90 

  # State Pension 
  sys.nmt_bens.pensions.abolished = false
  sys.nmt_bens.pensions.new_state_pension = 250.70 
  # pension_start_date = Date( 2016, 04, 06 )
  sys.nmt_bens.pensions.cat_a  = 192.10 
  sys.nmt_bens.pensions.cat_b  = 192.10 
  sys.nmt_bens.pensions.cat_b_survivor = 115.05  # TODO: CHECK. Widower gets 192.10, spouse 115.05. See how treated in code.
  sys.nmt_bens.pensions.cat_d  = 115.05

  # Bereavement 
  sys.nmt_bens.bereavement.abolished = false
  # higher effectively just means 'with children'; 
  sys.nmt_bens.bereavement.lump_sum_higher = 3_500  
  sys.nmt_bens.bereavement.lump_sum_lower = 2_500  
  sys.nmt_bens.bereavement.higher = 350  
  sys.nmt_bens.bereavement.lower = 100  

  # Widow's Pension 
  sys.nmt_bens.widows_pension.abolished = false
  sys.nmt_bens.widows_pension.industrial_higher = 192.10  
  sys.nmt_bens.widows_pension.industrial_lower = 57.63   
  sys.nmt_bens.widows_pension.standard_rate = 162.15  
  sys.nmt_bens.widows_pension.parent = 162.15
  sys.nmt_bens.widows_pension.ages = collect(54:-1:45)
  sys.nmt_bens.widows_pension.age_amounts = [150.80, 139.45, 128.10, 116.75, 105.40,
    94.05, 82.70, 71.35, 60.00, 48.65]

  # These are just defaults - same since forever.
  sys.nmt_bens.winter_fuel.income_limit = 35_000.0 # 
  sys.nmt_bens.winter_fuel.amounts = [0.0, 200.0, 300]
  sys.nmt_bens.winter_fuel.upper_age = 80

  # Maternity 
  sys.nmt_bens.maternity.abolished = false
  sys.nmt_bens.maternity.rate = 201.11
  sys.nmt_bens.smp = 201.11  

  # Benefit Cap 
  sys.bencap.abolished = false
  sys.bencap.outside_london_single = 283.71 
  sys.bencap.outside_london_couple = 423.46  
  sys.bencap.inside_london_single = 326.29  
  sys.bencap.inside_london_couple = 486.98  
  sys.bencap.uc_incomes_limit = 16 *  sys.minwage.wage_per_hour[end] * WEEKS_PER_MONTH

  # UBI
  sys.ubi.abolished = true
  # this is scheme 2 in https://www.researchgate.net/publication/365024969_Universal_Basic_Income_is_affordable_and_feasible_evidence_from_UK_economic_microsimulation_modelling1
  sys.ubi.adult_amount = 7_540.0
  sys.ubi.child_amount= 3_276.0
  sys.ubi.universal_pension = 9_880.0
  sys.ubi.adult_age = 17
  sys.ubi.retirement_age = 66

  # https://www.gov.uk/government/publications/pension-tax-allowance-explainer/pension-tax-allowance-explainer
  # exactly 52 weeks here is right, not WEEKS_PER_YEAR
  sys.it.pensioner_allowance = ceil(max(0.0,
    sys.nmt_bens.pensions.new_state_pension*52 - 
    sys.it.personal_allowance ))
  sys.it.pensioner_allowance_withdrawal_rate = 100/3


  # Council Tax
  # TODO - 27/28 not set until Feb/Mar 2027.
  sys.loctax.ct.band_d = Dict(
    [
      :ENGLAND  => 2_280.0, # TODO: UPDATE
      :WALES    => 2_170.0, # TODO: UPDATE
      :SCOTLAND => 1_421.0, # TODO: UPDATE
      :LONDON => 2_280.0,   # TODO: UPDATE
      :NIRELAND => -99999.99
    ] )

  # FIXME? Update BRMA path for 2027/28
  brmapath = joinpath( qualified_artifact( "augdata" ), "brma-2023-2024-country-averages.csv")  # TODO: UPDATE
  sys.hr.brmas = loadBRMAs( 4, Float64, brmapath )

  # here so it's always on 
  # COMMENT: Scottish Child Payment not in PDF - need separate Scottish source
  sys.scottish_child_payment.abolished = false
  sys.scottish_child_payment.amounts = [40.0, 29.20, 0.0]  # ESTIMATE - see Scottish file
  sys.scottish_child_payment.maximum_ages = [0, 15, 99]

  # NEW Household Energy Payments
  sys.other_benefits.hep.abolished = false
  sys.other_benefits.hep.amount = 100.0
  sys.other_benefits.hep.qualifying_ct_bands = Set([Band_A,Band_B,Band_C,Band_D])
  sys.other_benefits.hep.passported_bens = IncomeSet()
  
end
