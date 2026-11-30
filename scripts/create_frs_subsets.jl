#=
Cut the model datasets out of a UK-wide build made by scripts/create_data_to.jl.

    julia --project=. scripts/create_frs_subsets.jl <builddir> <first_year> <last_year> <outroot> [scotland|uk|both] [uk_year]

e.g.
    julia --project=. scripts/create_frs_subsets.jl /mnt/data/ScotBen/data/rebuild-2026-11/new-2015-2023 2015 2023 /mnt/data/ScotBen/artifacts-new-incomes uk 2023

The build files are only read, never changed. Writes:

* scotland: <outroot>/scottish-frs-data/{households,people}.tab, every year, region == Scotland
  (as scripts/create_scottish_subset.jl). weights.tab, weights-la.tab and
  local-nomis-frs-wage-relativities.tab are not made here.
* uk: <outroot>/uk-frs-data/{households,people,README.md}, all regions, one year
  (default: the build's last year), as the old uk-frs-data artifact was.

Existing files in the output directories are overwritten.
=#
using CSV, DataFrames, Dates

length( ARGS ) in 4:6 || error( "usage: create_frs_subsets.jl <builddir> <first_year> <last_year> <outroot> [scotland|uk|both] [uk_year]" )
const BUILD_DIR = ARGS[1]
const FIRST_YEAR = parse( Int, ARGS[2] )
const LAST_YEAR = parse( Int, ARGS[3] )
const OUT_ROOT = ARGS[4]
const WHICH = length( ARGS ) >= 5 ? ARGS[5] : "both"
const UK_YEAR = length( ARGS ) >= 6 ? parse( Int, ARGS[6] ) : LAST_YEAR
WHICH in ("scotland","uk","both") || error( "which must be scotland, uk or both, not $WHICH" )

hhfile = joinpath( BUILD_DIR, "model_households-$(FIRST_YEAR)-$(LAST_YEAR)-w-enums-2.tab" )
ppfile = joinpath( BUILD_DIR, "model_people-$(FIRST_YEAR)-$(LAST_YEAR)-w-enums-2.tab" )
hhs = CSV.read( hhfile, DataFrame; delim='\t' )
pps = CSV.read( ppfile, DataFrame; delim='\t' )
println( "read $(nrow(hhs)) households, $(nrow(pps)) people from $BUILD_DIR" )

"""
Write the households selected by `keep` and their people to `dir`.
"""
function write_subset( dir::String, keep::BitVector )
    mkpath( dir )
    shhs = sort( hhs[keep, :], [:data_year, :hid] )
    spps = sort( semijoin( pps, shhs, on=[:hid, :data_year] ), [:data_year, :pid] )
    CSV.write( joinpath( dir, "households.tab" ), shhs; delim='\t' )
    CSV.write( joinpath( dir, "people.tab" ), spps; delim='\t' )
    println( "wrote $(nrow(shhs)) households, $(nrow(spps)) people to $dir" )
    return nrow(shhs), nrow(spps)
end

if WHICH in ("scotland","both")
    write_subset( joinpath( OUT_ROOT, "scottish-frs-data" ), hhs.region .== "Scotland" )
end

if WHICH in ("uk","both")
    UK_YEAR in hhs.data_year || error( "no $UK_YEAR households in $hhfile" )
    dir = joinpath( OUT_ROOT, "uk-frs-data" )
    nh, np = write_subset( dir, hhs.data_year .== UK_YEAR )
    write( joinpath( dir, "README.md" ), """
    # Actual UK FRS Data $UK_YEAR

    $UK_YEAR FRS based UK data, all regions: $nh households, $np people.
    Made $(today()) by scripts/create_frs_subsets.jl from

        $hhfile
        $ppfile
    """ )
end
