using Test
using ScottishTaxBenefitModel
using .Definitions
using .ModelHousehold: Household
using .ExampleHelpers
using .RunSettings: Settings
using .WeightingData: LA_CODES, psr_band, private_rent_means, local_rent_factors,
    update_local_rent!, init_local_rent_relativities
using .FRSHouseholdGetter
using CSV, DataFrames

"Write a relativities file with relativity `f(ccode, b)` for every council and band."
function write_relativities( f )
    fname = tempname() * ".tab"
    d = DataFrame( ccode = String[], bedrooms = Int[], relativity = Float64[] )
    for cc in LA_CODES, b in 1:4
        push!( d, (string(cc), b, f(cc,b)) )
    end
    CSV.write( fname, d; delim='\t' )
    return fname
end

# not called make_hh: that would hide ExampleHelpers.make_hh from the tests that run after this one
function make_rent_test_hh( tenure, bedrooms, rent, weight )
    hh = deepcopy( get_example( single_hh ))
    hh.tenure = tenure
    hh.bedrooms = bedrooms
    hh.gross_rent = rent
    hh.weight = weight
    return hh
end

@testset "local rent scaling: unit" begin
    @test psr_band(0) == 1
    @test psr_band(1) == 1
    @test psr_band(3) == 3
    @test psr_band(7) == 4

    settings = Settings()
    settings.ccode = :S12000036 # City of Edinburgh
    settings.local_rent_relativities_file = write_relativities( (cc,b) -> cc == :S12000036 ? 1.5 : 0.8 )
    @test init_local_rent_relativities( settings; reset=true ) == 32*4

    # national weights
    hhs = [
        make_rent_test_hh( Private_Rented_Unfurnished, 2, 200.0, 1.0 ),
        make_rent_test_hh( Private_Rented_Furnished,   2, 100.0, 1.0 ),
        make_rent_test_hh( Council_Rented,             2,  80.0, 1.0 ),  # not private: ignored and unchanged
        make_rent_test_hh( Private_Rented_Unfurnished, 2,   0.0, 5.0 ),  # zero rent: ignored and unchanged
        make_rent_test_hh( Owned_outright,             3,   0.0, 1.0 ) ]
    scot = private_rent_means( hhs )
    @test scot[2] ≈ 150.0
    @test !haskey( scot, 3 )

    # council weights: tilt towards the dearer flat
    lhhs = deepcopy( hhs )
    lhhs[1].weight = 3.0
    la = private_rent_means( lhhs )
    @test la[2] ≈ (3*200 + 100) / 4           # 175

    f = local_rent_factors( settings, scot, la )
    @test f[2] ≈ 1.5 * 150 / 175
    for hh in lhhs
        update_local_rent!( hh, f )
    end
    # council-weighted mean hits model_scot * relativity, composition not double counted
    @test private_rent_means( lhhs )[2] ≈ 150 * 1.5
    @test lhhs[3].gross_rent == 80.0
    @test lhhs[4].gross_rent == 0.0
    # identical weights and relativity 1 => factor 1
    settings.local_rent_relativities_file = write_relativities( (cc,b) -> 1.0 )
    init_local_rent_relativities( settings; reset=true )
    @test all( values( local_rent_factors( settings, scot, scot )) .≈ 1.0 )
    # a different file in the settings is picked up without reset=true
    settings.local_rent_relativities_file = write_relativities( (cc,b) -> 2.0 )
    @test all( values( local_rent_factors( settings, scot, scot )) .≈ 2.0 )

    # the default is a bare file name, found in augdata
    @test Settings().local_rent_relativities_file == "psr-la-rent-relativities-psr2026.tab"
    @test init_local_rent_relativities( Settings(); reset=true ) == 32*4

    # missing council/band is an error, not a silent 1.0
    bad = tempname() * ".tab"
    CSV.write( bad, DataFrame( ccode=["S12000036"], bedrooms=[1], relativity=[1.0] ); delim='\t' )
    settings.local_rent_relativities_file = bad
    @test_throws ErrorException init_local_rent_relativities( settings; reset=true )
end

#
# Needs the FRS/ScotBen data artifacts, like the other local-level tests.
#
@testset "local rent scaling: local run" begin
    settings = Settings()
    settings.do_local_run = true
    settings.do_local_rent_scaling = true
    rels = Dict( 1=>1.4, 2=>1.5, 3=>1.6, 4=>1.45 )
    settings.local_rent_relativities_file = write_relativities( (cc,b) -> rels[b] )
    init_local_rent_relativities( settings; reset=true )
    FRSHouseholdGetter.initialise( settings; reset=true )
    scot = private_rent_means( FRSHouseholdGetter.BACKUP_HOUSEHOLDS.hhlds )
    for cc in [:S12000036, :S12000049]
        settings.ccode = cc
        FRSHouseholdGetter.restore()
        FRSHouseholdGetter.set_local_weights_and_incomes!( settings; reset=false )
        la = private_rent_means( FRSHouseholdGetter.MODEL_HOUSEHOLDS.hhlds )
        for b in keys( la )
            @test la[b] ≈ scot[b] * rels[b] rtol=1e-8
        end
        # non-private renters untouched
        for (hh, bk) in zip( FRSHouseholdGetter.MODEL_HOUSEHOLDS.hhlds, FRSHouseholdGetter.BACKUP_HOUSEHOLDS.hhlds )
            is_private_renter( hh.tenure ) || @test hh.gross_rent == bk.gross_rent
        end
    end
    # A, B, A gives the same rents as A: restore() resets them, nothing compounds
    settings.ccode = :S12000036
    FRSHouseholdGetter.restore()
    FRSHouseholdGetter.set_local_weights_and_incomes!( settings; reset=false )
    r1 = [hh.gross_rent for hh in FRSHouseholdGetter.MODEL_HOUSEHOLDS.hhlds]
    settings.ccode = :S12000049
    FRSHouseholdGetter.restore()
    FRSHouseholdGetter.set_local_weights_and_incomes!( settings; reset=false )
    settings.ccode = :S12000036
    FRSHouseholdGetter.restore()
    FRSHouseholdGetter.set_local_weights_and_incomes!( settings; reset=false )
    r2 = [hh.gross_rent for hh in FRSHouseholdGetter.MODEL_HOUSEHOLDS.hhlds]
    @test r1 == r2
    # flag off: rents identical to the backup
    settings.do_local_rent_scaling = false
    FRSHouseholdGetter.restore()
    FRSHouseholdGetter.set_local_weights_and_incomes!( settings; reset=false )
    @test [hh.gross_rent for hh in FRSHouseholdGetter.MODEL_HOUSEHOLDS.hhlds] ==
          [hh.gross_rent for hh in FRSHouseholdGetter.BACKUP_HOUSEHOLDS.hhlds]
    # leave national weights and rents in place for the tests that follow in runtests.jl
    FRSHouseholdGetter.restore()
end
