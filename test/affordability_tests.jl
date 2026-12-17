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

using .MinimumIncomeStandard: household_mis, mis_params
using .ModelHousehold: get_benefit_units
using .Results: affordability_cost
using .STBOutput: make_household_results_frame, fill_hh_frame_row!, affordability_summary

@testset "Affordability against the Minimum Income Standard" begin

    @testset "measure and status" begin
        a = calc_affordability_of(; cost=100.0, income=400.0, mis_line=250.0,
            measures=(cost_income_ratio, mis_residual_level))
        @test a.mis_residual_level ≈ 50.0
        @test isnan( a.residual_income_level ) # not asked for
        @test isnan( calc_affordability_of(; cost=100.0, income=400.0 ).mis_residual_level )
        @test affordability_status( NaN, 100.0 ) == afford_undefined
        @test affordability_status( 0.0, 100.0 ) == afford_ok
        @test affordability_status( -50.0, 100.0 ) == afford_cost_induced  # fine with no cost
        @test affordability_status( -100.0, 100.0 ) == afford_cost_induced # exactly at the line with no cost
        @test affordability_status( -150.0, 100.0 ) == afford_low_income
    end

    sys = get_default_system_for_fin_year( 2026; scotland=true )

    @testset "off by default" begin
        hres = do_one_calc( deepcopy( get_example( single_hh )), sys, Settings() )
        @test isnan( hres.mis_ahc )
    end

    @testset "households" begin
        settings = Settings()
        settings.do_mis_calculations = true
        # MIS needs no poverty line: affordability is calculated anyway
        settings.poverty_line_source = pl_first_sys
        frame = make_household_results_frame( Float64, 6 )
        row = 0
        for ex in [single_hh, single_parent_hh, cpl_w_2_children_hh], childcare in [true, false]
            settings.mis_deduct_childcare = childcare
            hh = deepcopy( get_example( ex ))
            hh.tenure = Private_Rented_Unfurnished
            hh.gross_rent = 150.0
            hres = do_one_calc( hh, sys, settings )
            @test hres.mis_ahc ≈ household_mis( get_benefit_units( hh ), sys.age_limits, mis_params( settings ))
            cc = childcare ? sum( p.cost_of_childcare for p in values( hh.people )) : 0.0
            aff = hres.affordability[aff_gross_housing_costs]
            @test aff.mis_residual_level ≈ hres.ahc_net_income - cc - hres.mis_ahc
            @test isnan( aff.residual_income_level ) # no poverty line set
            @test isnan( hres.affordability[aff_gross_rent].mis_residual_level )
            row += 1
            fill_hh_frame_row!( frame[row,:], hh, hres )
            @test frame[row, :mis_ahc] ≈ hres.mis_ahc
            @test frame[row, :aff_gross_housing_costs_mis_residual_level_status] ==
                affordability_status( aff.mis_residual_level, affordability_cost( hres, hh, aff_gross_housing_costs ))
            @test frame[row, :aff_gross_housing_costs_residual_income_level_status] == afford_undefined
        end
        # summaries: the MIS residual is reported, the (uncalculated) poverty-line one isn't
        @test unique( frame.tenure_group ) == [Private_Renter]
        for weight in (:weight, :weighted_people)
            s = affordability_summary( frame; weight )
            @test Set( s.residuals.measure ) == Set( [:aff_gross_housing_costs_mis_residual_level] )
            all_row = s.residuals[s.residuals.group .== "All", :]
            @test all_row.pct_cost_induced[1] + all_row.pct_low_income[1] ≈ all_row.pct_below_zero[1]
            @test haskey( s.bands, :aff_gross_housing_costs_mis_residual_level )
        end
    end

    @testset "tenure groups" begin
        @test [tenure_group( t ) for t in instances( Tenure_Type )] == [
            Other_Tenure,                   # Missing_Tenure_Type
            Social_Renter, Social_Renter,   # council, housing association
            Private_Renter, Private_Renter,  # unfurnished, furnished
            Owner_Occupier, Owner_Occupier, # mortgaged, outright
            Other_Tenure, Other_Tenure ]    # rent free, squats
        settings = Settings()
        settings.do_mis_calculations = true
        settings.poverty_line_source = pl_first_sys
        tenures = [Owned_outright, Rent_free, Council_Rented, Private_Rented_Furnished, Housing_Association]
        frame = make_household_results_frame( Float64, length( tenures ))
        for (row, ten) in enumerate( tenures )
            hh = deepcopy( get_example( single_hh ))
            hh.tenure = ten
            hh.weight = 1.0
            fill_hh_frame_row!( frame[row,:], hh, do_one_calc( hh, sys, settings ))
        end
        @test frame.tenure_group == tenure_group.( tenures )
        # default: one set of results by tenure group, in reporting order, "All" first
        s = affordability_summary( frame )
        @test unique( s.residuals.group ) == ["All", "Private_Renter", "Social_Renter", "Owner_Occupier", "Other_Tenure"]
        @test names( s.bands[:aff_gross_housing_costs_mis_residual_level] ) ==
            ["band", "All", "Private_Renter", "Social_Renter", "Owner_Occupier", "Other_Tenure"]
        # social renters are 2 of the 5 households
        soc = s.ratios[(s.ratios.group .== "Social_Renter") .& (s.ratios.measure .== :aff_gross_rent_cost_income_ratio), :]
        @test soc.households[1] ≈ 2.0
        # the detailed tenures are still a choice, as is no grouping
        @test "Council_Rented" in affordability_summary( frame; by = :tenure ).residuals.group
        @test unique( affordability_summary( frame; by = nothing ).residuals.group ) == ["All"]
        @test_throws ErrorException affordability_summary( frame; by = :no_such_column )
        @test Settings().affordability_by == :tenure_group
    end
end
