module CostOfLivingPayments

using ScottishTaxBenefitModel
using .ModelHousehold
using .STBParameters
using .Results
using .RunSettings 
using .Incomes

export calc_household_energy_payment!

function calc_household_energy_payment!( 
    hr :: HouseholdResult, 
    hh :: Household,    
    hep :: HouseholdEnergyPayment )
    head = get_head( hh )
    if hh.ct_band ∈ hep.qualifying_ct_bands || 
       has_any( hr, hep.passported_bens... )
       hr.bus[1].pers[head.pid].income[cost_of_living_payment] += hep.amount
    end
end

end