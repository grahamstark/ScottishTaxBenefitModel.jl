using Test

using Observables

using ScottishTaxBenefitModel

using .Definitions
using .ExampleHelpers
using .GeneralTaxComponents: RateBands
using .HealthRegressions
using .Intermediate: MTIntermediate, make_intermediate    
using .ModelHousehold: count,Household, le_age, ge_age
using .Monitor: Progress
using .Results: aggregate!, init_household_result
using .RunSettings
using .Incomes
using .STBParameters
using .UBI: calc_UBI!,make_ubi_post_adjustments! 

sys = get_system( year=2019, scotland=true )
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


@testset "UBI Pre Adjustments" begin

    sys = get_system( year=2019, scotland = true )
    println( typeof(sys.it.non_savings_income))
    sys.ubi.abolished = false
    sys.ubi.mt_bens_treatment = ub_as_is
    make_ubi_pre_adjustments!( sys )
    @test sys.uc.abolished == false
    @test sys.lmt.isa_jsa_esa_abolished == false
    @test sys.lmt.savings_credit.abolished == false
    @test sys.lmt.ctr.abolished == false
    @test sys.lmt.hb.abolished == false
    @test sys.lmt.working_tax_credit.abolished == false
    @test sys.lmt.child_tax_credit.abolished == false

    sys.ubi.mt_bens_treatment = ub_keep_housing
    make_ubi_pre_adjustments!( sys )
    @test sys.lmt.isa_jsa_esa_abolished == true
    @test sys.lmt.savings_credit.abolished == true
    @test sys.lmt.ctr.abolished == false
    @test sys.lmt.hb.abolished == false
    @test sys.lmt.working_tax_credit.abolished == true
    @test sys.lmt.child_tax_credit.abolished == true
    # Worried about inadvertently doing this twice .. should
    # make no difference.
    make_ubi_pre_adjustments!( sys )
    @test sys.lmt.isa_jsa_esa_abolished == true
    @test sys.lmt.savings_credit.abolished == true
    @test sys.lmt.ctr.abolished == false
    @test sys.lmt.hb.abolished == false
    @test sys.lmt.working_tax_credit.abolished == true
    @test sys.lmt.child_tax_credit.abolished == true

    @test basic_income in sys.lmt.income_rules.sc_incomes 
    @test ! (basic_income in sys.it.non_savings_income)

end


@testset "UBI Post Adjustments" begin
    
    sys = get_system( year=2019, scotland = true )
    sys.ubi.abolished = false
    res1 = do_one_run(
        settings,
        [sys],
        obs )
    sys.ubi.mt_bens_treatment = ub_keep_housing
    res2 = do_one_run(
        settings,
        [sys],
        obs )
    # dodo finish
end

@testset "example tests" begin
    # TODO FINISH

end


@testset "Basic UBI Tests" begin
    
    for (hht,hh) in get_all_examples()
        intermed = make_intermediate( 
            DEFAULT_NUM_TYPE,
            settings,
            hh, 
            sys.hours_limits, 
            sys.age_limits, 
            sys.child_limits )
        for ent in instances( UBEntitlement )
            hres = init_household_result( hh )
            sys.ubi.entitlement = ent
            calc_UBI!(
                hres,
                hh,
                sys.ubi,
                sys.lmt,
                sys.uc,    
                intermed,
                sys.hours_limits,
                sys.minwage
            )
            aggregate!( hres, hh, settings )
            numkids = ModelHousehold.count( hh, le_age, sys.ubi.adult_age-1 )
            numpens = ModelHousehold.count( hh, ge_age, sys.ubi.retirement_age)
            numpeeps = length( hh.people )[1]
            numads = numpeeps - numpens - numkids

            ubit = numkids*sys.ubi.child_amount+
                numads*sys.ubi.adult_amount+
                numpens*sys.ubi.universal_pension
            if ent == ub_ent_all
                @test hres.income[basic_income] ≈ ubit
            elseif ent == ub_ent_all_but_non_jobseekers
                # FIXME expand this ti BUs and Dan's elig categories
            elseif ent == ub_ent_only_in_work 

            elseif ent == ub_ent_only_not_in_work

            else

            end
            println( "$hht : adults=$numads pens=$numpens child=$numkids => ubi=$ubit")        
        end
        # Dan's income thresholds
        sys.ubi.entitlement = ub_ent_all
        for thresh in [-1,20_000,50_000,125_000]
            hres = init_household_result( hh )
            sys.ubi.income_limit = thresh/WEEKS_PER_YEAR
            calc_UBI!(
                hres,
                hh,
                sys.ubi,
                sys.lmt,
                sys.uc,    
                intermed,
                sys.hours_limits,
                sys.minwage
            )
            aggregate!( hres, hh, settings )
            # TODO test the f**k out of this
            bi = hres.income[basic_income]
            println( "hh $(hht)  thresh=$thresh bi=$bi")
        end
            #=
            Only those with incomes less than £20k are entitled to the full benefit
Only those with incomes less than £50k are entitled to the full benefit
Only those with incomes less than £125k are entitled to the full benefit 
            =#
    end
    # restore
    sys.ubi.entitlement = ub_ent_all
    # todo make_ubi_pre_adjustments
    # toto make_ubi_post_adjustments

end


"""

"""
#=

recreate base numbers for Conjoint paper revisions

=#
@testset "Conjoint Base Case " begin
    settings = Settings()# get_all_uk_settings_2023()
    # FIXME haven't had time to create UK datasets so TEMP TEMP
    # jam on Scottish but leave the RUK tax system for now.
    # settings.target_nation = N_Scotland
    # settings.included_nations = [N_Scotland]

    settings.do_marginal_rates = false
    settings.requested_threads = 4
    settings.means_tested_routing = uc_full
    settings.do_health_estimates = true
    # settings.ineq_income_measure = bhc_net_income # FIXME TEMP
    """
    load 23/4 SCOTLAND for now, because no latest UK wide data prepared
    """
    sys1 = STBParameters.get_default_system_for_fin_year( 2023, scotland=true )
    sys2 = deepcopy( sys1)
    # end function map_features!( tb :: TaxBenefitSystem, facs :: Factors )
    sys2.ubi.abolished = false
    sys2.ubi.mt_bens_treatment = ub_as_is # ub_keep_housing
        # "Child - £0; Adult - £63; Pensioner - £190"
    sys2.ubi.adult_amount = 63
    sys2.ubi.child_amount = 0
    sys2.ubi.universal_pension = 190


    # "Basic rate - 20%; Higher rate - 40%; Additional rate - 45%"
    # FIXME reinstate when using England sys2.it.non_savings_rates = [0.2, 0.4, 0.45 ]
    sys2.ubi.entitlement = ub_ent_all
    sys2.ubi.income_limit = -1.0
    sys = [sys1,sys2]
    make_ubi_pre_adjustments!( sys2 )
    summary,results,settings = do_basic_run( settings, sys; reset=true )
    health = do_health_regressions!( results, settings ) 
    #=
    Base.acquire(HEALTH_SEMAPHORE) do
        health = do_health_regressions!( results, settings )       
    end
    =#
    ∇mental_health = (health[2].depressed-health[1].depressed)/health[1].depressed
    ∇poverty = summary.poverty[2].all_poverty.headcount - summary.poverty[1].all_poverty.headcount
    ∇inequality = summary.inequality[2].all_inequality.gini - summary.inequality[1].all_inequality.gini
    # println( summary )
    ∇cost_bn = (summary.income_summary[1][:,:net_cost][2] - summary.income_summary[1][:,:net_cost][1])/1_000_000_000
    ∇child_poverty_pct = (summary.child_poverty[2].prop -    summary.child_poverty[1].prop)*100

end