using Test
using ScottishTaxBenefitModel
using .ModelHousehold
using .Results
using .Intermediate: MTIntermediate, make_intermediate    
using .ScottishBenefits
using .Incomes
using .ExampleHelpers
using .RunSettings 
using .SingleHouseholdCalculations: do_one_calc
using .STBParameters: get_default_system_for_fin_year

sys = get_system(year=2019, scotland=true )
settings = Settings()
@testset "Scottish Child Payment" begin
    
    for (hht,hh) in get_all_examples()
        bus = get_benefit_units( hh )
        intermed = make_intermediate( 
            DEFAULT_NUM_TYPE,
            settings,
            hh,  
            sys.hours_limits,
            sys.age_limits,
            sys.child_limits )
        hres = init_household_result( hh )
        hhead = get_head( hh )
        hpid = hhead.pid
        for buno in eachindex(bus)
            bures = hres.bus[buno]
            bu = bus[buno]
            bint = intermed.buint[buno]
            ncs = num_children( bu )
            bhead = get_head( bus[buno ])
            bspouse = get_spouse( bus[buno ])
            if ncs > 0
                println( "on hhld $(hht)")
                # no qualifying benefit
                ages = fill( 6, ncs ) # 1 year too old
                set_childrens_ages!( hh, ages... )
                calc_scottish_child_payment!(
                    bures,
                    bu,
                    bint,
                    sys.scottish_child_payment 
                )
                aggregate!( bures )
                @test ! has_any( bures, scottish_child_payment )
                ti = rand( sys.scottish_child_payment.qualifying_benefits )
                bures.pers[bhead.pid].income[ti] = 1.0
                calc_scottish_child_payment!(
                    bures,
                    bu,
                    bint,
                    sys.scottish_child_payment 
                )
                aggregate!( bures )
                # still should be zero since all over age
                @test ! has_any( bures, scottish_child_payment )
                # all qualify on age
                ages = fill( 3, ncs ) 
                set_childrens_ages!( hh, ages... )
                calc_scottish_child_payment!(
                    bures,
                    bu,
                    bint,
                    sys.scottish_child_payment 
                )
                aggregate!( bures )
                @test bures.income[scottish_child_payment] == ncs*10
                # 1 qualifying 
                set_childrens_ages!( hh, 3,8,9,10,12 )
                calc_scottish_child_payment!(
                    bures,
                    bu,
                    bint,
                    sys.scottish_child_payment
                )
                aggregate!( bures )
                @test bures.income[scottish_child_payment] == 10
                # child limit: all age-qualifying but capped at 1
                if ncs >= 2
                    ages = fill( 3, ncs )
                    set_childrens_ages!( hh, ages... )
                    limited_scp = deepcopy( sys.scottish_child_payment )
                    limited_scp.max_num_children = 1
                    calc_scottish_child_payment!(
                        bures,
                        bu,
                        bint,
                        limited_scp
                    )
                    aggregate!( bures )
                    @test bures.income[scottish_child_payment] == 10
                end
            end # with children
        end
    end

end

#
# DHP mitigation, following the Scottish DHP guidance manual 2025
# (docs/dhp-guidance-2025.txt): while there is HB, or UC including an amount for
# rent, DHP = min( rooms reduction + cap reduction, rent ); otherwise nothing.
# So DHP is paid in full until UC/HB runs out, then stops: a real notch.
#
function dhp_calc( hh, gross, sys, settings; wage = 15.0 )
    set_wage!( get_head( hh ), gross, wage; switch_status=true )
    hres = do_one_calc( hh, sys, settings )
    bres = hres.bus[1]
    return (; uc = hres.income[universal_credit], 
        hb = hres.income[housing_benefit],
        dhp = hres.income[discretionary_housing_payment], 
        he = bres.uc.housing_element,
        rrd = hres.housing.rooms_rent_reduction, 
        benred = bres.bencap.reduction,
        net = hres.ahc_net_income )
end

@testset "DHP: bedroom tax fully mitigated while on UC" begin
    dsys = get_default_system_for_fin_year( 2026; scotland=true )
    dset = Settings()
    dset.means_tested_routing = uc_full
    # single adult, council tenant, 2 bedrooms: one spare room
    hh = crude_construct_hh( "council", 2, 100.0, "single", 0, 0 )
    r0 = dhp_calc( hh, 0.0, dsys, dset )
    @test r0.rrd ≈ 14.0 # 14% of £100; one bedroom allowed at any age
    @test r0.dhp ≈ 14.0
    prev = r0
    saw_drop = false
    for gross in 5.0:5.0:1500.0
        r = dhp_calc( hh, gross, dsys, dset )
        if r.uc > 0 && r.he > 0
            @test r.dhp ≈ min( r.rrd + r.benred, 100.0 )
        else
            @test r.dhp == 0
            if prev.uc > 0 # UC has just run out: the whole DHP goes at once
                saw_drop = true
                @test prev.dhp ≈ 14.0
                @test r.net - prev.net < -10.0
            end
        end
        prev = r
    end
    @test saw_drop
    nsys = deepcopy( dsys )
    nsys.scottish_adjustments.mitigate_bedroom_tax = false
    @test dhp_calc( hh, 0.0, nsys, dset ).dhp == 0
end

@testset "DHP: benefit cap mitigation, UC and HB" begin
    dsys = get_default_system_for_fin_year( 2026; scotland=true )
    # large family, high rent, no earnings: capped
    hh = crude_construct_hh( "council", 3, 400.0, "couple", 2, 2 )
    for routing in [uc_full, lmt_full]
        dset = Settings()
        dset.means_tested_routing = routing
        r = dhp_calc( hh, 0.0, dsys, dset )
        @test r.benred > 0
        @test (routing == uc_full ? r.uc : r.hb) > 0
        @test r.dhp ≈ min( r.rrd + r.benred, 400.0 )
        # no duplication with housing support already paid (guidance 8.3)
        routing == lmt_full && @test r.hb + r.dhp <= 400.0 + 1e-6
        nsys = deepcopy( dsys )
        nsys.scottish_adjustments.mitigate_benefit_cap = false
        @test dhp_calc( hh, 0.0, nsys, dset ).dhp ≈ r.rrd
    end
end
