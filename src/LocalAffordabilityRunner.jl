module LocalTaxRunner

using CSV, DataFrames
using Format
using StatsBase
using ArgCheck
using PrettyTables
using CairoMakie
using JLD2

using ScottishTaxBenefitModel
using .LocalLevelCalculations
using .Definitions
using .ModelHousehold
using .FRSHouseholdGetter
using .Intermediate
using .Weighting
using .RunSettings
using .STBParameters
using .Incomes
using .Results
using .TimeSeriesUtils
using .TheEqualiser
using .LocalLevelCalculations
using .Uprating: load_prices
using .SingleHouseholdCalculations: do_one_calc
using .STBOutput
using .Monitor: Progress
using .Runner: do_one_run
using .Utils: pretty

const WEIGHTS = WS(DataFrame())

"""
Note ATM this is Scotland only!
"""
function do_local_level_run(; 
    systems :: Vector{TaxBenefitSystem}, 
    settings::Settings, 
    observer :: Observable,
    reset = false,
    restore = false )::Vector
    @argcheck settings.target_nation == N_Scotland
    # lazy load reweights
    observer[]=Progress( settings.uuid, "do-one-run-start", 0, 0, 0, 0 )     
    
    revtab = []
    num_threads = min( nthreads(), settings.requested_threads )
    # always load data
    if reset || (settings.num_households == 0)
        @time settings.num_households, settings.num_people, nhh2 = 
            FRSHouseholdGetter.initialise( settings )
        if settings.benefit_generosity_estimates_available
            BenefitGenerosity.initialise()  
            observer[]= Progress( 
                settings.uuid, "disability_eligibility", 0, 0, 0, settings.num_households )
            for sysno in 1:num_systems
                adjust_disability_eligibility!( params[sysno].nmt_bens )
            end
        end
    end
    start,stop = make_start_stops( settings.num_households, num_threads )
    observer[] =Progress( settings.uuid, "starting",0, 0, 0, settings.num_households )
    observer[]= Progress( settings.uuid, "weights", 0, 0, 0, 0  )
    base_cost = get_base_cost( ;
        settings = settings, base_sys=system[1], observer = observer )
    # always reload data at the end so we haven't messed up councils and weights
    if restore
        @time settings.num_households, settings.num_people, nhh2 = 
            FRSHouseholdGetter.initialise( settings )
    end
    return revtab
end


end