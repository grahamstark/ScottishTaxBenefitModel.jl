#=
Non-interactive data build: one or more FRS years, to an explicit directory.

    julia --project=. scripts/create_data_to.jl <first_year> <last_year> <outdir>
    e.g. julia --project=. scripts/create_data_to.jl 2023 2023 /mnt/data/ScotBen/data/rebuild-2026-11/old

Unlike scripts/create_data.jl (used from a REPL with Revise), this includes
the creation code explicitly, so it runs standalone.
=#
length( ARGS ) == 3 || error( "usage: create_data_to.jl <first_year> <last_year> <outdir>" )
const FIRST_YEAR = parse( Int, ARGS[1] )
const LAST_YEAR = parse( Int, ARGS[2] )
const OUTDIR = ARGS[3]

using ScottishTaxBenefitModel
using Revise   # the creation files do `using Revise`
include( joinpath( @__DIR__, "..", "src", "HouseholdMappingFRS_Only.jl" ))
include( joinpath( @__DIR__, "..", "src", "frs_hbai_creation_libs.jl" ))

@time create_data( years = FIRST_YEAR:LAST_YEAR, outdir = OUTDIR )
println( "written to ", OUTDIR )
