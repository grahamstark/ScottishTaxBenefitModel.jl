using Test

using Observables

using ScottishTaxBenefitModel

using .Definitions
using .ExampleHelpers
using .Intermediate: MTIntermediate, make_intermediate    
using .ModelHousehold: count,Household, le_age, ge_age
using .Monitor: Progress
using .Results: aggregate!, init_household_result
using .RunSettings
using .Incomes
using .STBParameters
using .CostOfLivingPayments

sys = get_system( year=2027, scotland=true )
sys.ubi.abolished = false

settings = Settings()

# observer = Observer(Progress("",0,0,0))
tot = 0
obs = Observable( Progress(settings.uuid,"",0,0,0,0))
of = on(obs) do p
    global tot
    println(p)

    tot += p.step
    println(tot)
end


@testset "Household Energy Payment" begin
    
    for (hht,hh) in get_all_examples()
        intermed = make_intermediate( 
            DEFAULT_NUM_TYPE,
            settings,
            hh, 
            sys.hours_limits, 
            sys.age_limits, 
            sys.child_limits )
        hh.ct_band = Band_A
        @show hh.ct_band
        head = get_head( hh )
        hres = init_household_result( hh )        
        calc_household_energy_payment!( hres, hh, sys.other_benefits.hep )
        @show hres.bus[1].pers[head.pid].income
        @test hres.bus[1].pers[head.pid].income[cost_of_living_payment] > 0
        hh.ct_band = Band_H
        hres = init_household_result( hh )        
        calc_household_energy_payment!( hres, hh, sys.other_benefits.hep )
        @test hres.bus[1].pers[head.pid].income[cost_of_living_payment] == 0
        
    end

end


using .SingleHouseholdCalculations: do_one_calc

"""
Total `cost_of_living_payment` across everyone in the household result.
"""
function total_col_payment( hres )
    t = 0.0
    for bu in hres.bus
        for (pid,pres) in bu.pers
            t += pres.income[cost_of_living_payment]
        end
    end
    t
end

@testset "Household Energy Payment through do_one_calc" begin
    # rUK (England) 2027/8 system: HEP on, £100 a year to bands A-D, one per household.
    ruk = get_system( year=2027, scotland=false )
    @test ! ruk.other_benefits.hep.abolished
    @test ruk.other_benefits.hep.amount ≈ 100.0/WEEKS_PER_YEAR
    # England only: switched off in the Scottish system.
    sys = get_system( year=2027, scotland=true )
    @test sys.other_benefits.hep.abolished
    # The example households are Scottish (a full calculation needs Scottish council
    # tax tables), so test the mechanism with the Scottish system and the English HEP.
    sys.other_benefits.hep = deepcopy( ruk.other_benefits.hep )
    sys_off = deepcopy( sys )
    sys_off.other_benefits.hep.abolished = true
    for (hht,hh) in get_all_examples()
        for band in [Band_A, Band_D]
            hh.ct_band = band
            hres = do_one_calc( hh, sys )
            # exactly one payment per household, however many benefit units
            @test total_col_payment( hres ) ≈ 100.0/WEEKS_PER_YEAR
            @test hres.bus[1].pers[get_head(hh).pid].income[cost_of_living_payment] ≈ 100.0/WEEKS_PER_YEAR
            # abolished: nothing paid
            @test total_col_payment( do_one_calc( hh, sys_off )) == 0
        end
        for band in [Band_E, Band_H]
            hh.ct_band = band
            @test total_col_payment( do_one_calc( hh, sys )) == 0
        end
    end
end
