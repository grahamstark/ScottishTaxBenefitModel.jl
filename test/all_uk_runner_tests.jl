using Test
using CSV
using ArgCheck
using DataFrames
using StatsBase
using BenchmarkTools
using PrettyTables
using Observables
using ScottishTaxBenefitModel
using .GeneralTaxComponents
using .HealthRegressions
using .STBParameters
using .Runner: do_one_run
using .RunSettings
using .Utils
using .Monitor: Progress
using .ExampleHelpers
using .STBOutput: make_poverty_line, summarise_inc_frame, 
    dump_frames, summarise_frames!, make_gain_lose


BenchmarkTools.DEFAULT_PARAMETERS.seconds = 120
BenchmarkTools.DEFAULT_PARAMETERS.samples = 2


const targets = [ :label,
    :income_tax,  :national_insurance,  :local_taxes,  :benefit_loan_repayments,  
    :student_loan_repayments,  :care_insurance_premiums,  :child_benefit,  :state_pension,  
    :bereavement_support_payment,  :armed_forces_compensation_scheme,  :war_widows_pension,  
    :severe_disability_allowance,  :attendance_allowance,  :carers_allowance,  
    :industrial_injuries_disablement_benefit,  :incapacity_benefit,  :pip_daily_living,  
    :pip_mobility,  :dla_care,  :dla_mobility,  
    :education_allowances,  :foster_care_payments,  :maternity_allowance,  
    :maternity_grant,  :funeral_payment,  :other_state_benefits,  :friendly_society_benefits,  
    :training_allowances,  :jsa_contributory,  :guardians_allowance,  
    :widows_payment,  :winter_heating_payment,  :working_tax_credit,  :child_tax_credit,  
    :esa_income_related,  :income_support,  :pension_credit,  
    :savings_credit,  :jsa_income_based,  
    :housing_benefit,  :free_school_meals,  :universal_credit,  :other_benefits]

@testset "UK Basic Run" begin
    summary, results, settings = do_basic_uk_run()
    #=
    # typeof( results )
    # println( results )
    outps_pre = create_health_indicator( 
        results.hh[1], 
        summary.deciles[1], 
        obs,
        settings )
    sz = size( outps_pre )
    println( "size $(results.hh[1])" )
    sz = size( results.hh[1] )
    # println( "results.hh[1] size $sz" )
    outps_post = create_health_indicator( 
        results.hh[2], 
        summary.deciles[2], 
        obs,
        settings )
    println( "outps_post=$outps_post")
    CSV.write( "/home/graham_s/tmp/income_summary_uk.csv", summary.income_summary[1])
    sf_pre = summarise_sf12( outps_pre, settings )
    sf_post = summarise_sf12( outps_post, settings )
    =#
end