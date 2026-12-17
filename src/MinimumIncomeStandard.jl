module MinimumIncomeStandard
#
# The Minimum Income Standard (MIS), after housing costs: the weekly budget a family
# needs for a minimum acceptable standard of living, excluding rent, council tax,
# water charges and childcare. Built from the component values of the 2026 MIS
# (Centre for Research in Social Policy, Loughborough University, for JRF), costed
# in April 2026 prices and uprated here by CPI to the run's target quarter.
#
# Like `EquivalenceScales`, this only works out a household's budget from who is in
# it. Comparing that with income is `Affordability`'s job: see
# `Results.calc_affordability!` and the `mis_residual_level` measure.
#
# Structure of a family's budget (`mis_breakdown`):
#   baseline     - by family type: single/couple working age, single/couple pensioner,
#                  or lone parent/couple with 1..n children (capped at the largest size
#                  published: lp+3, couple+4; extra children still add child costs and mileage);
#   children     - one element per child, by age band;
#   small items  - household goods, personal goods, social and cultural participation:
#                  amounts triggered by the mix of children's ages (one-off purchases
#                  spread over years);
#   motoring     - families with children only: fixed cost + cost per mile × weekly miles.
#
# Age bands: infant 0-1, preschool 2-4, primary 5-10, secondary 11+. Dependent children
# aged 16-19 in ScotBen (in full-time non-advanced education) are costed as secondary.
#
# Known gaps against CRSP's published reference totals (under £1/wk, about 0.1% of the
# budget; see test/minimum_income_standard_tests.jl): households with a 2-4 year old
# are about 77p low (implied preschool element 79.57 vs the 78.80 used); 3+ child
# households with a secondary-age child about 45p high against that; lone parent with
# an infant 4p low. The couple + infant target used is CRSP's workbook total (656.35),
# not the published 668.66, which the components don't reproduce.
#
using ScottishTaxBenefitModel
using .Definitions: upr_cpi
using .ModelHousehold: BenefitUnit, BenefitUnits
using .RunSettings: Settings
using .STBParameters: AgeLimits, reached_state_pension_age
using .Uprating: uprate, load_prices

export MISParams, MISFamily, mis_breakdown, mis_ahc, mis_family, household_mis,
    uprate_mis, mis_price_factor, mis_params

"""
One MIS family (a benefit unit): 1 or 2 adults, and the children's ages.
`pensioner` is only used for families without children.
"""
Base.@kwdef struct MISFamily
    adults :: Int
    pensioner :: Bool = false
    child_ages :: Vector{Int} = Int[]
end

"""
MIS component values, £ per week, at `price_year`/`price_q` prices. Use `mis_params(settings)`
for values uprated to the run's target quarter.
"""
Base.@kwdef struct MISParams
    price_year :: Int = 2026
    price_q :: Int = 2  # MIS 2026 is costed in April 2026 prices
    add_child_costs :: Bool = true

    # baselines
    base_single :: Float64 = 310.2514388
    base_couple :: Float64 = 526.0315381
    base_pens_single :: Float64 = 237.4291846
    base_pens_couple :: Float64 = 405.650617
    base_lp :: Vector{Float64} = [313.55, 317.20, 335.91]          # 1..3 children
    base_cpl :: Vector{Float64} = [487.85, 486.59, 491.07, 486.97]  # 1..4 children

    # age bands (inclusive upper ages); MIS is costed on English school years
    infant_max :: Int = 1
    preschool_max :: Int = 4
    primary_max :: Int = 10

    # per child, by age band
    child_infant :: Float64 = 66.15
    child_preschool :: Float64 = 78.80
    child_primary :: Float64 = 118.12
    child_secondary :: Float64 = 182.45

    # household goods
    hg_any_primary :: Float64 = 0.02194
    hg_any_0_5 :: Float64 = 2.874009
    hg_any_0_12 :: Float64 = 0.338586

    # personal goods
    pg_any_0_1 :: Float64 = 0.126655251
    pg_any_0_4 :: Float64 = 0.678623
    pg_any_0_12 :: Float64 = 0.081045
    pg_any_2_primary :: Float64 = 0.040144
    pg_gt1_0_5 :: Float64 = 1.139897
    pg_four_all_under2 :: Float64 = 1.13989726
    pg_any_over5 :: Float64 = 0.121567986

    # social and cultural participation
    so_1or2_secondary :: Float64 = 0.966409749
    so_3or4_secondary :: Float64 = 1.413494846
    so_gt1_secondary :: Float64 = 0.284342414
    so_gt1_prim_or_sec :: Float64 = 0.741656711
    so_lt3_with_school :: Float64 = 27.11763353  # < 3 children, any of primary/secondary age
    so_lt3_no_school :: Float64 = 14.8468552
    so_gt2_with_school :: Float64 = 17.08863201
    so_gt2_no_school :: Float64 = 30.46063404

    # motoring: fixed £/wk + £ per mile × weekly miles
    car_fixed_big :: Float64 = 64.69291409
    car_fixed_small :: Float64 = 58.37121636
    car_var_big :: Float64 = 0.182450118
    car_var_small :: Float64 = 0.120413745
    miles_lp :: Float64 = 184.674
    miles_cpl :: Float64 = 185.1151
    miles_infant :: Float64 = 22.78356
    miles_preschool :: Float64 = 22.78356
    miles_primary :: Float64 = 45.03014
    miles_secondary :: Float64 = 23.8137
end

# MISParams fields that are not £ amounts, so never uprated (the Int and Bool fields aren't either)
const NOT_MONEY = (:miles_lp, :miles_cpl, :miles_infant, :miles_preschool, :miles_primary, :miles_secondary)

@enum AgeBand infant preschool primary secondary

function age_band( age :: Integer, p :: MISParams ) :: AgeBand
    age <= p.infant_max && return infant
    age <= p.preschool_max && return preschool
    age <= p.primary_max && return primary
    return secondary
end

by_band( b :: AgeBand, inf, pre, pri, sec ) =
    b == infant ? inf : b == preschool ? pre : b == primary ? pri : sec

function baseline( f :: MISFamily, p :: MISParams )
    n = length( f.child_ages )
    if n == 0
        if f.pensioner
            return f.adults == 1 ? p.base_pens_single : p.base_pens_couple
        end
        return f.adults == 1 ? p.base_single : p.base_couple
    end
    v = f.adults == 1 ? p.base_lp : p.base_cpl
    return v[min( n, length( v ))]
end

function child_costs( f :: MISFamily, p :: MISParams )
    p.add_child_costs || return 0.0
    sum(( by_band( age_band( a, p ), p.child_infant, p.child_preschool,
        p.child_primary, p.child_secondary ) for a in f.child_ages ); init=0.0 )
end

function household_goods( f :: MISFamily, p :: MISParams )
    a = f.child_ages
    (any( x -> age_band( x, p ) == primary, a ) ? p.hg_any_primary : 0.0) +
    (any( <=(5), a ) ? p.hg_any_0_5 : 0.0) +
    (any( <=(12), a ) ? p.hg_any_0_12 : 0.0)
end

function personal_goods( f :: MISFamily, p :: MISParams )
    a = f.child_ages
    (any( <=(1), a ) ? p.pg_any_0_1 : 0.0) +
    (any( <=(4), a ) ? p.pg_any_0_4 : 0.0) +
    (any( <=(12), a ) ? p.pg_any_0_12 : 0.0) +
    (any( x -> 2 <= x <= p.primary_max, a ) ? p.pg_any_2_primary : 0.0) +
    (count( <=(5), a ) > 1 ? p.pg_gt1_0_5 : 0.0) +
    (length( a ) == 4 && all( <(2), a ) ? p.pg_four_all_under2 : 0.0) +
    (any( >(5), a ) ? p.pg_any_over5 : 0.0)
end

function social( f :: MISFamily, p :: MISParams )
    n = length( f.child_ages )
    n == 0 && return 0.0
    bands = age_band.( f.child_ages, Ref( p ))
    nsec = count( ==(secondary), bands )
    nschool = nsec + count( ==(primary), bands )
    v = (1 <= nsec <= 2 ? p.so_1or2_secondary : 0.0) +
        (3 <= nsec <= 4 ? p.so_3or4_secondary : 0.0) +
        (nsec > 1 ? p.so_gt1_secondary : 0.0) +
        (nschool > 1 ? p.so_gt1_prim_or_sec : 0.0)
    # four mutually exclusive family size × school age groups
    v += n < 3 ? (nschool > 0 ? p.so_lt3_with_school : p.so_lt3_no_school) :
                 (nschool > 0 ? p.so_gt2_with_school : p.so_gt2_no_school)
    return v
end

"""
Big car: couple with 4+ children, or with 3 where any is below secondary age;
lone parent with 3+ children, none of secondary age.
"""
function big_car( f :: MISFamily, p :: MISParams ) :: Bool
    n = length( f.child_ages )
    bands = age_band.( f.child_ages, Ref( p ))
    if f.adults == 2
        return n >= 4 || (n == 3 && any( !=(secondary), bands ))
    end
    return n >= 3 && ! any( ==(secondary), bands )
end

function motoring( f :: MISFamily, p :: MISParams )
    isempty( f.child_ages ) && return 0.0 # no car without children
    miles = (f.adults == 1 ? p.miles_lp : p.miles_cpl) +
        sum( by_band( age_band( a, p ), p.miles_infant, p.miles_preschool,
            p.miles_primary, p.miles_secondary ) for a in f.child_ages )
    return big_car( f, p ) ?
        p.car_fixed_big + p.car_var_big * miles :
        p.car_fixed_small + p.car_var_small * miles
end

"""
The family's MIS AHC budget, £pw, by component, plus `total`.
"""
function mis_breakdown( f :: MISFamily, p :: MISParams = MISParams() ) :: NamedTuple
    @assert f.adults in (1, 2) "MIS families have 1 or 2 adults; got $(f.adults)"
    c = (
        baseline = baseline( f, p ),
        children = child_costs( f, p ),
        household_goods = household_goods( f, p ),
        personal_goods = personal_goods( f, p ),
        social = social( f, p ),
        motoring = motoring( f, p ))
    return merge( c, (total = sum( c ),))
end

mis_ahc( f :: MISFamily, p :: MISParams = MISParams() ) :: Float64 = mis_breakdown( f, p ).total

"""
MIS family for a benefit unit. A pensioner family has no children and every adult over
state pension age (the system's `age_limits`, checked as elsewhere in the model).
# GKS FIXME - there's a very similar idea to this in EquivalenceScales. Merge?
"""
function mis_family( bu :: BenefitUnit, age_limits :: AgeLimits ) :: MISFamily
    child_ages = Int[bu.people[pid].age for pid in bu.children]
    pensioner = isempty( child_ages ) && all( bu.adults ) do pid
        pers = bu.people[pid]
        reached_state_pension_age( age_limits, pers.age, pers.sex )
    end
    return MISFamily(; adults = length( bu.adults ), pensioner, child_ages )
end

"""
Household MIS: the sum of each benefit unit's MIS, so no allowance for sharing
between units (the upper bound of the household's needs).
"""
household_mis( bus :: BenefitUnits, age_limits :: AgeLimits, p :: MISParams ) :: Float64 =
    sum( mis_ahc( mis_family( bu, age_limits ), p ) for bu in bus )

"""
Copy of `p` with every £ amount multiplied by `factor`. Ages, miles and flags are
unchanged; motoring is uprated through its £ per mile.
GKS FIXME we have a plan to uprate all parameters using annotations to the fields - 
make sure we include this one.
"""
function uprate_mis( p :: MISParams, factor :: Real ) :: MISParams
    vals = map( fieldnames( MISParams )) do f
        v = getfield( p, f )
        money = ! (f in NOT_MONEY) &&
            (v isa AbstractFloat || v isa AbstractVector{<:AbstractFloat})
        money ? v .* factor : v
    end
    return MISParams( vals... )
end

"""
CPI(run's target quarter) / CPI(MIS price quarter), from the model's own `indexes.tab`.
Above 1 for runs priced after April 2026, below 1 before.
"""
function mis_price_factor( p :: MISParams, settings :: Settings ) :: Float64
    load_prices( settings ) # no-op if the prices are loaded already
    return uprate( 1.0, p.price_year, p.price_q, upr_cpi )
end

# Default MIS values uprated to one target quarter, made once and shared by every
# household (and thread) in a run.
const MIS_CACHE = Ref{Union{Nothing, Tuple{Int, Int, MISParams}}}( nothing )
const MIS_LOCK = ReentrantLock()

"""
The default MIS values, uprated by CPI to `settings.to_y`/`to_q`. Computed once per
target quarter.
"""
function mis_params( settings :: Settings ) :: MISParams
    c = MIS_CACHE[]
    if isnothing( c ) || c[1] != settings.to_y || c[2] != settings.to_q
        c = lock( MIS_LOCK ) do
            c2 = MIS_CACHE[]
            if isnothing( c2 ) || c2[1] != settings.to_y || c2[2] != settings.to_q
                base = MISParams()
                c2 = (settings.to_y, settings.to_q, uprate_mis( base, mis_price_factor( base, settings )))
                MIS_CACHE[] = c2
            end
            c2
        end
    end
    return c[3]
end

end # module
