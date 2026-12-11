#=
Local-authority weights, local wage relativities and national weights for the
Scottish FRS in a data directory laid out like /mnt/data/ScotBen/artifacts/.

    julia --project=. scripts/create_local_data.jl <datadir> [la wages national]

e.g.
    julia --project=. scripts/create_local_data.jl /mnt/data/ScotBen/artifacts-dec-2026

Writes into <datadir>/scottish-frs-data/ (replacing anything there):
    weights-la.tab                          (la)
    local-nomis-frs-wage-relativities.tab   (wages; needs weights-la.tab)
    weights.tab                             (national)

All three are only valid for the data years in `included_data_years`
(settings/defaults.toml), which are printed at the start: the model must be
run with the same years.

LA targets are read from /mnt/data/ScotBen/data/local/local_targets_2024 (load_census_2024).
The LA weighting only uses FRS fields (council tax band, tenure, bedrooms, dwelling),
so matching is switched off here.
=#
using ScottishTaxBenefitModel
using .DataStore
using .Definitions
using .FRSHouseholdGetter
using .LocalWeightGeneration
using .RunSettings
using .WeightingData
using CSV, DataFrames

length( ARGS ) >= 1 || error( "usage: create_local_data.jl <datadir> [la wages national]" )
const DATADIR = abspath( ARGS[1] )
const WHICH = length( ARGS ) > 1 ? ARGS[2:end] : ["la", "wages", "national"]
const FRSDIR = joinpath( DATADIR, "scottish-frs-data" )

isfile( joinpath( FRSDIR, "households.tab" )) || error( "no scottish-frs-data/households.tab in $DATADIR" )
islink( FRSDIR ) && error( "$FRSDIR is a symlink: writing would change the data it points to" )

function base_settings()
    settings = Settings()
    settings.use_shs = false
    settings.indirect_method = no_method
    settings.wealth_method = no_method
    settings.do_indirect_tax_calculations = false
    settings.do_legal_aid = false
    settings.weighting_strategy = dont_use_weights
    return settings
end

DataStore.with_local_data( DATADIR ) do
    settings = base_settings()
    println( "data years: $(settings.included_data_years)" )
    @assert RunSettings.get_data_artifact( settings ) == FRSDIR "data not read from $FRSDIR"

    if "la" in WHICH
        settings.num_households, settings.num_people = FRSHouseholdGetter.initialise( settings; reset=true )
        println( "LA weights for $(settings.num_households) households" )
        @time wd = create_la_weights( settings )
        CSV.write( joinpath( FRSDIR, "weights-la.tab" ), wd; delim='\t' )
    end
    if "wages" in WHICH
        settings = base_settings()
        settings.num_households, settings.num_people = FRSHouseholdGetter.initialise( settings; reset=true )
        WeightingData.init_local_weights( settings; reset=true ) # the weights-la.tab just written
        @time rd = LocalWeightGeneration.create_wage_relativities( settings )
        CSV.write( joinpath( FRSDIR, "local-nomis-frs-wage-relativities.tab" ), rd; delim='\t' )
    end
    if "national" in WHICH
        settings = base_settings()
        settings.weighting_strategy = use_runtime_computed_weights
        settings.num_households, settings.num_people = FRSHouseholdGetter.initialise( settings; reset=true )
        settings.output_dir = FRSDIR
        FRSHouseholdGetter.extract_weights_and_deciles( settings, "weights" )
        println( "national weights for $(settings.num_households) households written" )
    end
end
