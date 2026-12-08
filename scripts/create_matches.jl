#=
Match LCF (expenditure), SHS and WAS (wealth) donors to the Scottish FRS households
in a data directory laid out like /mnt/data/ScotBen/artifacts/ (one directory per dataset).

    julia --project=. scripts/create_matches.jl <datadir> [lcf shs was]

e.g.
    julia --project=. scripts/create_matches.jl tmp/frs-2024-test

<datadir>/scottish-frs-data/{households,people}.tab must exist (scripts/create_frs_subsets.jl).
Writes dataset.tab, matches.tab and README.md into
<datadir>/{scottish-lcf-expenditure,scottish-shs-data,scottish-was-wealth}, replacing
anything there. Every FRS year in scottish-frs-data is matched.

Donor years are set in the matching code: LCF.LCF_YEARS, SHS.SHS_YEARS, WAS.MATCHING_WAVE.

The FRS households are loaded once, with all matching and weighting switched off,
before the create_*_matches calls: those call FRSHouseholdGetter.initialise without
`reset`, so they reuse these households rather than loading the old matches.
=#
using ScottishTaxBenefitModel
using .DataStore
using .Definitions
using .FRSHouseholdGetter
using .MatchingLibs
using .RunSettings
using Dates, Random

length( ARGS ) >= 1 || error( "usage: create_matches.jl <datadir> [lcf shs was]" )
const DATADIR = abspath( ARGS[1] )
const WHICH = length( ARGS ) > 1 ? ARGS[2:end] : ["lcf", "shs", "was"]
const SEED = 20261208 # SHS local authority sampling (wsample)

isfile( joinpath( DATADIR, "scottish-frs-data", "households.tab" )) ||
    error( "no scottish-frs-data/households.tab in $DATADIR" )

function readme( dir, title, text )
    open( joinpath( dir, "README.md" ), "w" ) do io
        println( io, "# $title\n" )
        println( io, text )
        println( io, "\nMade $(today()) by scripts/create_matches.jl, against the Scottish FRS in" )
        println( io, "$(joinpath( DATADIR, "scottish-frs-data" )) (all years). Restricted: derived from UKDS data." )
    end
end

DataStore.with_local_data( DATADIR ) do
    settings = Settings()
    settings.included_data_years = []   # every FRS year in the dataset
    settings.use_shs = false
    settings.indirect_method = no_method
    settings.wealth_method = no_method
    settings.do_indirect_tax_calculations = false
    settings.do_legal_aid = false
    settings.weighting_strategy = dont_use_weights
    settings.num_households, settings.num_people = FRSHouseholdGetter.initialise( settings; reset=true )
    println( "matching $(settings.num_households) FRS households" )

    if "lcf" in WHICH
        dir = mkpath( joinpath( DATADIR, "scottish-lcf-expenditure" ))
        @time MatchingLibs.create_lcf_matches( dir )
        readme( dir, "LCF expenditure $(join( MatchingLibs.lcf.LCF_YEARS, ", " )) w/ Scotland matching",
            "Pooled UK LCF $(join( MatchingLibs.lcf.LCF_YEARS, ", " )) (dataset.tab; see src/matching/LCF.jl) and the matches of each Scottish FRS household to its LCF donors (matches.tab)." )
    end
    if "shs" in WHICH
        dir = mkpath( joinpath( DATADIR, "scottish-shs-data" ))
        Random.seed!( SEED )
        @time MatchingLibs.create_shs_matches( dir )
        readme( dir, "Scottish Household Surveys $(join( MatchingLibs.shs.SHS_YEARS, ", " )) and matching file",
            "Pooled SHS $(join( MatchingLibs.shs.SHS_YEARS, ", " )) subset (dataset.tab; see src/matching/SHS.jl) and matches to the Scottish FRS (matches.tab). LA sampling seeded with $SEED." )
    end
    if "was" in WHICH
        dir = mkpath( joinpath( DATADIR, "scottish-was-wealth" ))
        @time MatchingLibs.create_was_matches( dir )
        readme( dir, "WAS round $(MatchingLibs.was.MATCHING_WAVE) wealth w/ Scotland matching",
            "UK WAS round $(MatchingLibs.was.MATCHING_WAVE) subset (dataset.tab; see src/matching/WAS.jl) and matches to the Scottish FRS (matches.tab). Round 8 pension wealth uses ONS's revised DB valuation (ONS, 6 Dec 2024): not comparable with wave 7." )
    end
end
