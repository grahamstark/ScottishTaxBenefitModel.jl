using Test
using ScottishTaxBenefitModel
using .MinimumIncomeStandard
using .MinimumIncomeStandard: big_car
using .ModelHousehold: get_benefit_units
using .ExampleHelpers
using .RunSettings: Settings
using .STBParameters: get_default_system_for_fin_year
using .Uprating

# One age from the middle of each MIS age band, so band edges don't drive the results.
const INF, PRE, PRI, SEC = 0, 3, 7, 13

# (label, family, CRSP 2026 total £pw AHC, April 2026 prices)
const MIS_REFERENCE = [
    ("Single working age",            MISFamily(adults=1),                                   310.2514388),
    ("Couple working age",            MISFamily(adults=2),                                   526.0315381),
    ("Single pensioner",              MISFamily(adults=1, pensioner=true),                   237.4291846),
    ("Couple pensioner",              MISFamily(adults=2, pensioner=true),                   405.650617),
    ("LP, 0-1",                       MISFamily(adults=1, child_ages=[INF]),                 482.0372451),
    ("LP, 2-4 + primary",             MISFamily(adults=1, child_ages=[PRE, PRI]),            634.9386418),
    ("LP, 2-4 + primary + sec",       MISFamily(adults=1, child_ages=[PRE, PRI, SEC]),       830.1857321),
    # CRSP's workbook total; the published headline (668.66) isn't reproduced by the components
    ("Couple, 0-1",                   MISFamily(adults=2, child_ages=[INF]),                 656.350846),
    ("Couple, 2-4 + primary",         MISFamily(adults=2, child_ages=[PRE, PRI]),            804.3829272),
    ("Couple, 2-4 + primary + sec",   MISFamily(adults=2, child_ages=[PRE, PRI, SEC]),       1008.895105),
    ("Couple, 0-1 + 2-4 + pri + sec", MISFamily(adults=2, child_ages=[INF, PRE, PRI, SEC]),  1076.368734),
]

# 1p: the child elements and lp/couple baselines are entered to 2dp.
const MIS_TOL = 0.01

# Known gaps, under £1/wk (about 0.1%), left unresolved and documented in
# MinimumIncomeStandard.jl. Listed here so they can't grow unnoticed:
#  * any household with a 2-4 year old: about -0.77 (implied preschool element 79.57 vs 78.80)
#  * 3+ children including one of secondary age: a further +0.45 against that
#  * lone parent with an infant: -0.04
const MIS_KNOWN_GAP = Dict(
    "LP, 0-1"                       => 0.05,
    "LP, 2-4 + primary"             => 0.80,
    "LP, 2-4 + primary + sec"       => 0.35,
    "Couple, 2-4 + primary"         => 0.80,
    "Couple, 2-4 + primary + sec"   => 0.35,
    "Couple, 0-1 + 2-4 + pri + sec" => 0.35 )

@testset "Minimum Income Standard" begin

    p = MISParams()

    @testset "CRSP 2026 reference totals" begin
        for (lab, fam, target) in MIS_REFERENCE
            @testset "$lab" begin
                @test isapprox( mis_ahc( fam ), target; atol = get( MIS_KNOWN_GAP, lab, MIS_TOL ))
            end
        end
    end

    @testset "structure" begin
        for (lab, fam, _) in MIS_REFERENCE
            b = mis_breakdown( fam )
            comps = [v for (k, v) in pairs( b ) if k != :total]
            @test all( >=(0), comps )
            @test sum( comps ) ≈ b.total
        end
        # no car without children
        @test mis_breakdown( MISFamily(adults=2) ).motoring == 0
        @test mis_breakdown( MISFamily(adults=1, child_ages=[INF]) ).motoring > 0
        # big car rule
        @test big_car( MISFamily(adults=2, child_ages=[PRE, PRI, SEC]), p )
        @test ! big_car( MISFamily(adults=2, child_ages=[SEC, SEC, SEC]), p )
        @test big_car( MISFamily(adults=2, child_ages=[SEC, SEC, SEC, SEC]), p )
        @test ! big_car( MISFamily(adults=1, child_ages=[PRE, PRI, SEC]), p )
        @test big_car( MISFamily(adults=1, child_ages=[PRE, PRI, PRI]), p )
        # dependent children aged 16-19 are costed as secondary
        for age in 16:19
            @test mis_breakdown( MISFamily(adults=1, child_ages=[age]) ).children == p.child_secondary
        end
        # more children than the largest published family: capped baseline, extra child still costed
        b4 = mis_breakdown( MISFamily(adults=1, child_ages=[SEC, SEC, SEC, SEC]) )
        @test b4.baseline == p.base_lp[end]
        @test b4.children == 4 * p.child_secondary
        @test_throws AssertionError mis_ahc( MISFamily(adults=3) )
    end

    @testset "uprating" begin
        k = 1.1
        pu = uprate_mis( p, k )
        # every £ amount scales, so every budget scales exactly
        for (_, fam, _) in MIS_REFERENCE
            @test mis_ahc( fam, pu ) ≈ k * mis_ahc( fam, p )
        end
        # ages, miles and the price date don't
        @test pu.primary_max == p.primary_max
        @test pu.miles_cpl == p.miles_cpl
        @test (pu.price_year, pu.price_q) == (p.price_year, p.price_q)
        @test pu.car_var_big ≈ k * p.car_var_big
        @test uprate_mis( p, 1.0 ).base_lp == p.base_lp

        # the run's factor is CPI(target quarter) / CPI(2026 Q2), from indexes.tab
        settings = Settings()
        f = mis_price_factor( p, settings )
        cpi = Uprating.BASE_UPRATING_DATA
        at( y, q ) = cpi[(cpi.year .== y) .& (cpi.q .== q), :cpi][1]
        @test f ≈ at( settings.to_y, settings.to_q ) / at( 2026, 2 )
        @test mis_params( settings ).base_single ≈ f * p.base_single
        @test mis_params( settings ) === mis_params( settings ) # made once per target quarter
    end

    @testset "ScotBen households" begin
        sys = get_default_system_for_fin_year( 2026; scotland=true )
        al = sys.age_limits
        # single adult: working age, then pensioner
        hh = deepcopy( get_example( single_hh ))
        only( values( hh.people )).age = 30
        @test household_mis( get_benefit_units( hh ), al, p ) ≈ p.base_single
        only( values( hh.people )).age = 80
        @test household_mis( get_benefit_units( hh ), al, p ) ≈ p.base_pens_single
        # couple with two children aged 3 and 7
        hh = deepcopy( get_example( cpl_w_2_children_hh ))
        bu = only( get_benefit_units( hh ))
        for pid in bu.adults
            hh.people[pid].age = 40
        end
        for (pid, age) in zip( bu.children, [PRE, PRI] )
            hh.people[pid].age = age
        end
        bus = get_benefit_units( hh )
        fam = mis_family( only( bus ), al )
        @test (fam.adults, fam.pensioner, sort( fam.child_ages )) == (2, false, [PRE, PRI])
        @test household_mis( bus, al, p ) ≈ mis_ahc( MISFamily(adults=2, child_ages=[PRE, PRI]), p )
        # multi-benefit-unit household: the sum of each unit's MIS
        hh = deepcopy( get_example( mbu ))
        bus = get_benefit_units( hh )
        @test length( bus ) > 1
        @test household_mis( bus, al, p ) ≈ sum( mis_ahc( mis_family( bu, al ), p ) for bu in bus )
        @test household_mis( bus, al, p ) > mis_ahc( mis_family( bus[1], al ), p )
    end
end
