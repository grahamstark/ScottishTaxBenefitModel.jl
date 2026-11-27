#=
 https://www.slab.org.uk/solicitors/other-resources/key-cards/civil-keycard/
=#

"""
needed because json (inf) isn't supported and typemax(somefloattype) == Inf
"""
function inplaceoftypemax(T)
    return T(99999999999)
end

@with_kw mutable struct Expenses{T}
    housing               = Expense( false, T(100), inplaceoftypemax(T))
    childcare             = Expense( false, T(100), inplaceoftypemax(T))
    work_expenses         = Expense( false, T(100), inplaceoftypemax(T))
    maintenance           = Expense( false, T(100), inplaceoftypemax(T))
    repayments            = Expense( false, T(100), inplaceoftypemax(T))
end

const DEFAULT_LA_INCOME = IncludedItems(
    [
        wages,
        self_employment_income,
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
        trade_union_sick_and_strike_pay,
        

    ],
    [        
        income_tax,
        national_insurance,
        local_taxes        
    ] )

# https://www.slab.org.uk/solicitors/legal-aid-legislation/civil-legal-aid-regulations/the-civil-legal-aid-scotland-regulations-2002/#contS2
const DISREGARDED_BENEFITS_CIVIL = [
    # 5:
    student_loans,
    income_support,
    jsa_income_based, 
    esa_income_related, # ppt
    
    pension_credit,
    savings_credit,
    
    universal_credit, # ppt, but in case not
    # 7:
    attendance_allowance,
    carers_allowance,        
    carers_allowance_supplement,
    severe_disability_allowance,
    dla_care,
    dla_mobility,
    pip_daily_living,
    pip_mobility,
    scottish_child_payment, # should always be ppt
    cdp_care,
    cdp_mobility,
    pension_age_disability_payment,
    adp_daily_living,
    adp_mobility ]

# https://www.slab.org.uk/solicitors/legal-aid-legislation/advice-and-assistance/the-advice-and-assistance-scotland-regulations-1996/#contS2
# #5
const  DISREGARDED_BENEFITS_AA = [
    pip_daily_living,
    pip_mobility,
    cdp_care,
    cdp_mobility,
    pension_age_disability_payment,
    adp_daily_living,
    adp_mobility,
    dla_care,
    dla_mobility,
    severe_disability_allowance,
    state_pension,
    housing_benefit,
    council_tax_reduction,
    esa_income_related,
    jsa_income_based,
    esa_contributory,
    winter_heating_payment,
    attendance_allowance,
    bereavement_support_payment,
    child_benefit,
    guardians_allowance,
    incapacity_benefit,
    pension_credit,
    student_loans,
    carers_allowance_supplement,

    jsa_contributory,
    working_tax_credit,
    child_tax_credit,
    universal_credit,
    income_support ]

function zero_premia( RT :: DataType ) :: Premia
    prems = Premia{RT}()
    prems.family = zero( RT )
    prems.family_lone_parent = zero( RT ) # FIXME this is not used??
    prems.disabled_child = zero( RT )
    prems.carer_single = zero( RT )
    prems.carer_couple = zero( RT )
    prems.disability_single = zero( RT )
    prems.disability_couple = zero( RT )
    prems.enhanced_disability_child = zero( RT )
    prems.enhanced_disability_single = zero( RT )
    prems.enhanced_disability_couple = zero( RT )
    prems.severe_disability_single = zero( RT )
    prems.severe_disability_couple = zero( RT )
    prems.pensioner_is = zero( RT )
    return prems
end

"""
Since this isn't neeed in the main params - weekly anyway
"""
function weeklyise!( prems :: Premia; wpy = WEEKS_PER_YEAR )
    prems.family /= wpy
    prems.family_lone_parent /= wpy # FIXME this is not used??
    prems.disabled_child /= wpy
    prems.carer_single /= wpy
    prems.carer_couple /= wpy
    prems.disability_single /= wpy
    prems.disability_couple /= wpy
    prems.enhanced_disability_child /= wpy
    prems.enhanced_disability_single /= wpy
    prems.enhanced_disability_couple /= wpy
    prems.severe_disability_single /= wpy
    prems.severe_disability_couple /= wpy
    prems.pensioner_is /= wpy
end

function get_default_incomes( systype :: SystemType )::IncludedItems
    incs = deepcopy(DEFAULT_LA_INCOME)
    union!(incs.included, BENEFITS)
    if systype == sys_civil 
        setdiff!( incs.included, DISREGARDED_BENEFITS_CIVIL )
    else 
        setdiff!( incs.included, DISREGARDED_BENEFITS_AA )
    end
    # @show incs.included
    incs
end


@with_kw mutable struct OneLegalAidSys{RT}
    abolished = false
    title = ""
    systype = sys_civil
    gross_income_limit        = inplaceoftypemax(RT)
    incomes    :: IncludedItems = get_default_incomes( sys_civil ) 
    income_living_allowance           = zero(RT)
    income_partners_allowance         = RT(2529)
    income_other_dependants_allowance = RT(4056)
    income_child_allowance            = RT(4056)
    capital_allowances                = RT.([])    
    income_cont_type = cont_proportion 
    capital_cont_type = cont_proportion
    income_contribution_rates :: RateBands{RT} =  [0.0,33.0,50.0,100.0]
    income_contribution_limits :: RateBands{RT} =  [3_521.0, 11_540.0, 15_743, 26_239.0]        
    
    passported_benefits        = IncomeSet([
        income_support, 
        esa_income_related,
        jsa_income_based, 
        universal_credit])
    pensioner_age_limit        = 9999
    # capital from wealth tax
    included_capital = WealthSet([net_financial_wealth,net_physical_wealth,second_homes])
    expenses = Expenses{RT}()
    capital_contribution_rates  :: RateBands{RT} =  [0,100.0]
    capital_contribution_limits :: RateBands{RT} =  [7_853.0, 13_017.0]
    capital_disregard_limits = zeros(RT,0)
    capital_disregard_amounts = zeros(RT,0)
    use_inferred_capital = true
    premia = zero_premia(RT)
    uc_limit = zero(RT)
    uc_limit_type :: UCLimitType = uc_no_limit
    uc_use_earnings :: UCEarningsType = assessed_net_income
    include_mortgage_repayments = true
end

"""
# fixme we need default Civil sys as well
"""

function default_civil_sys( year::Integer, RT )::OneLegalAidSys
    if year == 2023
        return OneLegalAidSys{RT}()
    end
end

function default_aa_sys( year::Integer, RT )::OneLegalAidSys
    @assert year in [2023] "no sys yet for $year"
    aa = OneLegalAidSys{RT}()
    aa.incomes = get_default_incomes( sys_aa ) 
    if year == 2023
        aa.systype = sys_aa
        aa.income_living_allowance           = zero(RT)
        aa.income_partners_allowance         = RT(48.50) # note: these are civil /52 but rounded weirdly
        aa.income_other_dependants_allowance = RT(77.78)
        aa.income_child_allowance            = RT(77.78)
        aa.capital_contribution_rates=  [0.0]
        aa.capital_contribution_limits =  [1716.0]
        # there's got to be some rational explanation for this ...
        # this is just a weird way of saying 'everything above £105, with £7..
        aa.income_cont_type = cont_fixed
        aa.capital_cont_type = cont_proportion
        aa.pensioner_age_limit = 60
        aa.income_contribution_rates =  RT.(collect((0:7:135))); aa.income_contribution_rates[end]+=2
        aa.income_contribution_limits =  aa.income_contribution_rates .+ 105; aa.income_contribution_limits[end] += 5
        # this is not right; it's just 1st person 2nd ... 
        aa.capital_allowances         = RT.([335,200,fill(100,20)...])            
        aa.capital_disregard_limits :: RateBands{RT} =  [10,22,34,46,105]
        aa.capital_disregard_amounts :: RateBands{RT} =  [25_000,20_000,15_000,10_000,5_000]
        # allowances are all zero
        aa.expenses.housing = Expense( false, zero(RT), inplaceoftypemax(RT))
        aa.expenses.childcare = Expense( false, zero(RT), inplaceoftypemax(RT))
        aa.expenses.work_expenses = Expense( false, zero(RT), inplaceoftypemax(RT))
        aa.expenses.maintenance = Expense( false, zero(RT), inplaceoftypemax(RT))
        aa.expenses.repayments = Expense( false, zero(RT), inplaceoftypemax(RT))
    end
    aa
end

@with_kw mutable struct ScottishLegalAidSys{RT}
    civil = OneLegalAidSys{RT}()
    aa    = default_aa_sys( 2023, RT )
end

function weeklyise( ex :: Expense{T}; wpy = WEEKS_PER_YEAR ) :: Expense{T} where T
    max = ex.max
    v = ex.v
    if ex.is_flat
        v /= wpy
        if max < inplaceoftypemax(T)
            max /= wpy
        end
    else
        v /= 100 
    end
    return Expense( ex.is_flat, v, max )
end

function weeklyise!( ex :: Expenses; wpy = WEEKS_PER_YEAR )
    ex.housing = weeklyise( ex.housing )
    ex.childcare = weeklyise( ex.childcare )
    ex.work_expenses = weeklyise( ex.work_expenses )
    ex.maintenance = weeklyise( ex.maintenance )
    ex.repayments = weeklyise( ex.repayments )
end

"""
express aa weekly and civil annually
"""
function weeklyise!( la :: OneLegalAidSys )
    if la.systype == sys_aa
        # la.income_contribution_rates ./= 100
        # la.capital_contribution_rates ./= 100
        weeklyise!(la.expenses; wpy=1.0 )
        return 
    else
        la.uc_limit /= WEEKS_PER_YEAR
        la.income_living_allowance /= WEEKS_PER_YEAR
        la.income_partners_allowance         /= WEEKS_PER_YEAR
        la.income_other_dependants_allowance /= WEEKS_PER_YEAR
        la.income_child_allowance            /= WEEKS_PER_YEAR
        if la.income_cont_type == cont_proportion 
            la.income_contribution_rates ./= 100
        end
        la.income_contribution_limits ./= WEEKS_PER_YEAR
        if la.capital_cont_type == cont_proportion 
            la.capital_contribution_rates ./= 100.0
        end
        # la.capital_contribution_limits ./= WEEKS_PER_YEAR
        weeklyise!(la.expenses; wpy=WEEKS_PER_YEAR )
        weeklyise!(la.premia; wpy=WEEKS_PER_YEAR )
    end
end

function weeklyise!( sla :: ScottishLegalAidSys )
    weeklyise!( sla.civil )
    weeklyise!( sla.aa )
end