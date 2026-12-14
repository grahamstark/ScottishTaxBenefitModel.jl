using Test
using ScottishTaxBenefitModel
using .ModelHousehold
using .ExampleHouseholdGetter
using .Definitions
using .Incomes
using .FRSHouseholdGetter: get_household
using .Results: IndividualResult, map_incomes, TWO_ADS_EQ_SCALES
using .ExampleHelpers
using .RunSettings: Settings, get_default_poverty_line, eq_ahc_net_income,
    pl_pre_computed, pl_from_official, pl_first_sys
using .STBParameters: get_default_system_for_fin_year
using .SingleHouseholdCalculations: do_one_calc
using .Affordability

@testset "Affordability Tests" begin

    @testset "calc_affordability_of" begin
        a = calc_affordability_of(; cost=100.0, income=400.0, poverty_line=250.0 )
        @test a.cost_income_ratio ≈ 25.0
        @test a.residual_income_level ≈ 50.0
        # only what's asked for; the rest NaN, not 0
        r = calc_affordability_of(; cost=100.0, income=400.0, measures=(cost_income_ratio,))
        @test r.cost_income_ratio ≈ 25.0
        @test isnan( r.residual_income_level )
        # no income: ratio undefined, residual still meaningful (and negative)
        z = calc_affordability_of(; cost=100.0, income=0.0, poverty_line=250.0 )
        @test isnan( z.cost_income_ratio )
        @test z.residual_income_level ≈ -350.0
        @test isnan( calc_affordability_of(; cost=100.0, income=-5.0 ).cost_income_ratio )
    end

    @testset "a renting household" begin
        settings = Settings()
        sys = get_default_system_for_fin_year( 2025; scotland=true )
        # a line worked out during the run (pl_first_sys etc.) isn't known
        # when the household is calculated, so affordability is skipped
        settings.poverty_line_source = pl_first_sys
        hh = deepcopy( get_example( single_hh ))
        @test isempty( do_one_calc( hh, sys, settings ).affordability )
        for source in [pl_pre_computed, pl_from_official], ex in [single_hh, single_parent_hh, cpl_w_2_children_hh]
            settings.poverty_line_source = source
            hh = deepcopy( get_example( ex ))
            hh.tenure = Private_Rented_Unfurnished
            hh.gross_rent = 150.0
            hres = do_one_calc( hh, sys, settings )
            aff = hres.affordability
            @test Set( keys( aff )) == Set( instances( AffordItem ))
            inc = hres.bhc_net_income
            hb = hres.all_housing_benefits
            @test hres.net_rent ≈ max( 0.0, 150.0 - hb )
            if inc > 0
                @test aff[aff_gross_rent].cost_income_ratio ≈ 100*150.0/inc
            end
            if inc - hb > 0
                @test aff[aff_net_rent].cost_income_ratio ≈ 100*hres.net_rent/(inc-hb)
            end
            # residual on the full bill is AHC income less the household's AHC line
            pl = get_default_poverty_line( settings; override_line=eq_ahc_net_income ) *
                hh.equivalence_scales.oecd_ahc / TWO_ADS_EQ_SCALES.oecd_ahc
            @test aff[aff_gross_housing_costs].residual_income_level ≈ hres.ahc_net_income - pl
            @test isnan( aff[aff_gross_rent].residual_income_level )
            # just trying the thing from stbresults
            for (ak,av) in hres.affordability 
                for mk in instances(AffordabilityMeasures)
                    key = Symbol( string(ak)*"_"*string(mk))
                    v = av[mk]
                    # @show ak av mk key v
                    if ! isnan(v)
                       @show key v 
                    end
                end
            end
        end
    end
end
