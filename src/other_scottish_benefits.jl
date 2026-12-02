
# see: https://www.mygov.scot/pension-age-winter-heating-payment
# https://www.mygov.scot/help-energy-bills
@with_kw mutable struct OtherScottishBenefits{RT<:Number}
    todo = zero(RT)
    # https://www.mygov.scot/winter-heating-payment/eligibility
    winter_heating_amount = RT(59.75)
    winter_heating_qualifying_benefits = Set(Income[universal_credit,pension_credit])
    # universal-credit is only for disabled or child u5
    warm_home_discount :: RT = 150.0
    pension_age_winter_heating_payment = RT[105.55, 158.35, 211.15, 316.70]
    pension_age_winter_heating_payment_income_limit = 35_000.0
    pension_age_winter_heating_qualifying_benefits = IncomesSet([universal_credit, pension_credit, income_support, esa_income_related])
    child_winter_heating_payment :: RT = 265.50
    child_winter_heating_qualifying_benefits = IncomesSet([universal_credit, pension_credit, income_support, esa_income_related])
end

function weeklyise!( otb :: OtherScottishBenefits; wpm=WEEKS_PER_MONTH, wpy=WEEKS_PER_YEAR) 
    otb.winter_heating_amount /= wpy
    otb.pension_age_winter_heating_payment ./= wpy
    otb.pension_age_winter_heating_payment_income_limit /= wpy
    otb.child_winter_heating_payment /= wpy
end

function annualise!( otb :: OtherScottishBenefits; wpm=WEEKS_PER_MONTH, wpy=WEEKS_PER_YEAR) 
    otb.winter_heating_amount *= wpy
    otb.pension_age_winter_heating_payment .*= wpy
    otb.pension_age_winter_heating_payment_income_limit *= wpy
    otb.child_winter_heating_payment *= wpy
end
