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
# DHP bedroom-tax mitigation under UC: the DHP is limited to the help with
# rent UC actually gives, min(UC award, housing element), so it tapers away
# with the last of the UC award instead of stopping dead when UC reaches zero.
#
@testset "DHP bedroom tax mitigation tapers with UC" begin
    dsys = get_default_system_for_fin_year( 2026; scotland=true )
    dset = Settings()
    dset.means_tested_routing = uc_full
    # single adult, council tenant, 2 bedrooms: one spare room
    hh = crude_construct_hh( "council", 2, 100.0, "single", 0, 0 )
    head = get_head( hh )
    wage = 15.0
    function calc( gross; sys = dsys )
        set_wage!( head, gross, wage; switch_status=true )
        hres = do_one_calc( hh, sys, dset )
        bres = hres.bus[1]
        uc = hres.income[universal_credit]
        dhp = hres.income[discretionary_housing_payment]
        return (; uc, dhp, he = bres.uc.housing_element,
            target = hres.housing.rooms_rent_reduction + bres.bencap.reduction,
            net = hres.ahc_net_income )
    end
    r0 = calc( 0.0 )
    @test r0.target ≈ 14.0 # 14% of £100
    @test r0.dhp ≈ 14.0    # fully mitigated out of work
    prev = r0
    saw_taper = false
    saw_zero  = false
    for gross in 5.0:5.0:1500.0
        r = calc( gross )
        @test r.dhp ≈ min( r.target, r.uc, max( 0.0, r.he ))
        r.uc ≈ 0 && @test r.dhp ≈ 0
        saw_taper |= (0 < r.dhp < r.target - 0.01)
        saw_zero  |= (r.uc ≈ 0)
        # no notch: a £5 rise in earnings never costs more than about £5 net
        # (the DHP taper gives marginal rates just over 100%)
        @test r.net - prev.net > -6.0
        prev = r
    end
    @test saw_taper
    @test saw_zero
    # switched off: no DHP at all
    nsys = deepcopy( dsys )
    nsys.scottish_adjustments.mitigate_bedroom_tax = false
    @test calc( 0.0; sys = nsys ).dhp == 0
end
