#
# Build council x property-size rent relativities from the Scottish Government
# Private Sector Rent Statistics (PSR) open data, for ScotBen's local rent scaling
# (settings.do_local_rent_scaling / settings.local_rent_relativities_file).
#
# Input 1: "Private Rents Open Data" CSV, long format with columns
#          BRMA, Year, Measure, Beds, Value
#          Year = year to end September. Measure in Mean, Median, Lower Quartile,
#          Upper Quartile, Number of Records. Beds in 1-4 Bedroom, 1 Bedroom Shared
#          (spelt "shared" in some years). Scotland rows: Mean is a stock-weighted
#          average (SHS weights); quartiles are blank.
# Input 2: LA -> BRMA mapping (augdata la_to_brma_approx_mappings.csv: ccode, cname, bcode, bname)
#
# Output (tab-separated): ccode, cname, bcode, bname, bedrooms (1-4), years, relativity,
#          psr_records_per_year, fallback_to_smaller_band
#
#   relativity[ccode, b] = mean over `years` of PSR_mean[BRMA(ccode), b] / PSR_mean[Scotland, b]
#
# Usage:
#   julia --project scripts/make-psr-la-rent-relativities.jl <psr.csv> <la_to_brma.csv> <out.tab> 2024 2025
#
# Year choice: PSR year to end Sept Y covers Oct Y-1 to Sep Y. For financial year 2024/25
# (ScotBen to_y=2024, mid-year Q4 2024), average PSR years 2024 and 2025.
#
using CSV, DataFrames, Statistics

const SCOTLAND = "Scotland"
const MIN_RECORDS = 30   # mean records per year below this: use the next smaller band's relativity

norm_name( s ) = lowercase( replace( string(s), r"[^A-Za-z]" => "" ))

const BEDS = Dict( "1 bedroom" => 1, "2 bedroom" => 2, "3 bedroom" => 3, "4 bedroom" => 4 )

function make_relativities( psrfile, mapfile, years :: Vector{Int} ) :: DataFrame
    psr = CSV.File( psrfile ) |> DataFrame
    psr.bedrooms = [get( BEDS, lowercase(strip(b)), 0 ) for b in psr.Beds]   # shared rooms -> 0, dropped
    psr = psr[(psr.bedrooms .> 0) .& in.( psr.Year, Ref(years) ), :]
    for y in years
        y in psr.Year || error( "PSR year $y not in $psrfile" )
    end
    mean_of( brma, y, b, measure ) = begin
        r = psr[(norm_name.(psr.BRMA) .== norm_name(brma)) .& (psr.Year .== y) .&
                (psr.bedrooms .== b) .& (psr.Measure .== measure), :Value]
        length(r) == 1 && !ismissing(r[1]) || error( "need exactly one $measure for $brma $y $b bed" )
        Float64( r[1] )
    end
    lamap = CSV.File( mapfile ) |> DataFrame
    lamap = lamap[startswith.( string.(lamap.ccode), "S12" ), :]
    out = DataFrame()
    for la in eachrow( lamap )
        rel = Dict{Int,Float64}()
        nrec = Dict{Int,Float64}()
        for b in 1:4
            rel[b] = mean( mean_of( la.bname, y, b, "Mean" ) / mean_of( SCOTLAND, y, b, "Mean" ) for y in years )
            nrec[b] = mean( mean_of( la.bname, y, b, "Number of Records" ) for y in years )
        end
        for b in 1:4
            fb = b > 1 && nrec[b] < MIN_RECORDS
            push!( out, (
                ccode = strip(string(la.ccode)), cname = strip(string(la.cname)),
                bcode = strip(string(la.bcode)), bname = strip(string(la.bname)),
                bedrooms = b, years = join( years, "+" ),
                relativity = fb ? rel[b-1] : rel[b],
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
