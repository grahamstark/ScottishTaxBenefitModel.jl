#
# Build council x property-size rent relativities from the Scottish Government
# Private Sector Rent Statistics (PSR) open data, for ScotBen's local rent scaling
# (settings.do_local_rent_scaling / settings.local_rent_relativities_file).
#
# Input 1: PSR BRMA rents CSV, wide format with columns
#          bcode, bname, year, bedrooms, mean_monthly, median_monthly, lq_monthly, uq_monthly, n
#          bedrooms is 0-4 (0 = shared room, dropped); figures are £/month. One row per
#          bcode x year x bedrooms. A Scotland-wide row (bcode S92000003) gives the denominator;
#          its mean is a stock-weighted average (SHS weights).
# Input 2: LA -> BRMA mapping (augdata la_to_brma_approx_mappings.csv: ccode, cname, bcode, bname)
#
# Output (tab-separated): ccode, cname, bcode, bname, bedrooms (1-4), years, relativity,
#          psr_records_per_year, fallback_to_smaller_band
#
#   relativity[ccode, b] = mean over `years` of PSR_mean[BRMA(ccode), b] / PSR_mean[Scotland, b]
#
#   (£/month cancels out of this ratio, so the relativity is unitless regardless of the
#    rent column's units.)
#
# Usage:
#   julia --project scripts/make-psr-la-rent-relativities.jl <psr.csv> <la_to_brma.csv> <out.tab> <year> [year...]
#
# Year choice: PSR year to end Sept Y covers Oct Y-1 to Sep Y. Ideally average the PSR
# years either side of the modelled financial year: e.g. for 2024/25 (ScotBen to_y=2024,
# mid-year Q4 2024), years 2024 and 2025. psr-la-rent-relativities-psr2026.tab, for
# 2026/27, uses 2026 alone, because PSR 2027 isn't out until about November 2027.
#
# The model reads the output from the augdata artifact (the default
# settings.local_rent_relativities_file is a bare name, looked for there), so write it
# into the augdata being built, using that augdata's council -> BRMA mapping so the two agree:
#
#   A=/mnt/data/ScotBen/artifacts-dec-2026/augdata
#   julia --project scripts/make-psr-la-rent-relativities.jl data/local/psr_brma_rents.csv \
#       $A/la_to_brma_approx_mappings.csv $A/psr-la-rent-relativities-psr2026.tab 2026
#
using CSV, DataFrames, Statistics

const SCOTLAND_BCODE = "S92000003"
const MIN_RECORDS = 30   # mean records per year below this: use the nearest smaller band with enough

function make_relativities( psrfile, mapfile, years :: Vector{Int} ) :: DataFrame
    psr = CSV.File( psrfile ) |> DataFrame
    psr = psr[(psr.bedrooms .> 0) .& in.( psr.year, Ref(years) ), :]
    for y in years
        y in psr.year || error( "PSR year $y not in $psrfile" )
    end
    value_of( bcode, y, b, col ) = begin
        r = psr[(strip.(string.(psr.bcode)) .== strip(bcode)) .& (psr.year .== y) .& (psr.bedrooms .== b), col]
        length(r) == 1 && !ismissing(r[1]) || error( "need exactly one $col row for bcode=$bcode $y $b bed" )
        Float64( r[1] )
    end
    lamap = CSV.File( mapfile ) |> DataFrame
    lamap = lamap[startswith.( string.(lamap.ccode), "S12" ), :]
    out = DataFrame()
    for la in eachrow( lamap )
        rel = Dict{Int,Float64}()
        nrec = Dict{Int,Float64}()
        for b in 1:4
            rel[b] = mean( value_of( la.bcode, y, b, :mean_monthly ) / value_of( SCOTLAND_BCODE, y, b, :mean_monthly ) for y in years )
            nrec[b] = mean( value_of( la.bcode, y, b, :n ) for y in years )
        end
        for b in 1:4
            # small sample: fall back to the nearest smaller band that has enough records
            # (1 bedroom if none does)
            src = b
            while src > 1 && nrec[src] < MIN_RECORDS
                src -= 1
            end
            fb = src != b
            push!( out, (
                ccode = strip(string(la.ccode)), cname = strip(string(la.cname)),
                bcode = strip(string(la.bcode)), bname = strip(string(la.bname)),
                bedrooms = b, years = join( years, "+" ),
                relativity = rel[src],
                psr_records_per_year = nrec[b],
                fallback_to_smaller_band = fb ))
        end
    end
    return out
end

if abspath(PROGRAM_FILE) == @__FILE__
    length(ARGS) >= 4 || error( "usage: psr.csv la_to_brma.csv out.tab year [year...]" )
    years = parse.( Int, ARGS[4:end] )
    out = make_relativities( ARGS[1], ARGS[2], years )
    CSV.write( ARGS[3], out; delim='\t' )
    fb = out[out.fallback_to_smaller_band, :]
    nrow(fb) > 0 && @warn "Small PSR samples, used next smaller band" fb[:, [:cname, :bedrooms, :psr_records_per_year]]
    println( "wrote $(nrow(out)) rows to $(ARGS[3])" )
end
