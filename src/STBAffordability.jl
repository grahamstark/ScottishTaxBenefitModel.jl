module STBAffortability

using ScottishTaxBenefitModel
using .Affordability
using .Results
using .ModelHousehold
using .EnumeratedArrays
using .Definitions


@enum AffordItem gross_rent net_rent gross_housing_costs net_housing_cost heating # etc.
export AffordItem, gross_rent, net_rent, gross_housing_costs, net_housing_cost, heating # etc.
const AffordArray{T} = EnumeratedArray{AffordItem,T} where T <: Real
export AffordArray

const AffordMap{T} = Dict{AffordItem,AffordArray{T}} where T <: Real
export AffordMap

function calc_affordability!( 
    hres :: HouseholdResult, 
    hh :: Household,
    poverty_line ::Real )
    # 
    # scale per-person poverty line back up to the number of people
    # 
    poverty_line *= hh.equivalence_scales.oecd_bhc
    hres.affordability[gross_rent] = calc_affordability_of(; 
        cost=hh.gross_rent,
        gross_income=hres.gross_income,
        net_income=hres.net_income,
        disposable_income=hres.ahc_net_income,
        poverty_line=poverty_line )
    hres.affordability[net_rent] = calc_affordability_of(;
        cost=hres.net_rent,
        gross_income=hres.gross_income,
        net_income=hres.net_income,
        disposable_income=hres.ahc_net_income,
        poverty_line=poverty_line )
    hres.affordability[gross_housing_cost] = calc_affordability_of(;
        cost=hres.gross_housing_costs,
        gross_income=hres.gross_income,
        net_income=hres.net_income,
        disposable_income=hres.ahc_net_income,
        poverty_line=poverty_line )
    hres.affordability[net_housing_cost] = calc_affordability_of(;
        cost=hres.net_housing_costs,
        gross_income=hres.gross_income,
        net_income=hres.net_income,
        disposable_income=hres.ahc_net_income,
        poverty_line=poverty_line )
end

end
