#
# Local (council) runs for 2026/27, private renters, with local rent scaling.
# Untested sketch based on scripts/scottish-local-runs-2024.jl. Needs the rent-scaling changes
# (WeightingData / FRSHouseholdGetter / RunSettings) and the input files listed in INPUTS below.
# Ported to the Incomes enum (Dec 2026); gross income now excludes housing support.
#
# Usage: julia --project scripts/local-runs-2026-27-private-renters.jl
#
using ScottishTaxBenefitModel
using .Definitions
using .FRSHouseholdGetter
using .ModelHousehold
using .Monitor: Progress
using .Runner: do_one_run
using .RunSettings
using .Incomes
using .STBParameters
using .WeightingData
using .STBOutput: affordability_summary
using CSV, DataFrames, Observables, StatsBase

#
# INPUTS — every one of these has to exist for 2026/27 before the run means anything.
#
const INPUTS = (
    # Council x size rent relativities from the PSR open data
    # (scripts/make-psr-la-rent-relativities.jl). PSR 2026 is the latest year until ~Nov 2027.
    # A bare file name is looked for in augdata (WeightingData.local_rent_relativities_path).
    rent_relativities = "psr-la-rent-relativities-psr2026.tab",
    # Output folder
    outdir = joinpath( "output", "local-2026-27" ))

function wmedian( x, w )
    o = sortperm( x ); cw = cumsum( w[o] )
    x[o][searchsortedfirst( cw, cw[end]/2 )]
end

function settings_2026_27()
    s = Settings()
    s.run_name = "local-2026-27-prs"
    s.to_y = 2026                  # uprate everything to Oct-Dec 2026 (mid 2026/27)
    s.to_q = 4
    s.weighting_target_year = 2026
    # Council weights (weights-la.tab) and wage ratios exist only for the households in the
    # data build they were made from. Use that build's data years, or regenerate both
    # (LocalWeightGeneration.create_la_weights / create_wage_relativities) for a new pool.
    s.weighting_strategy = use_precomputed_weights
    s.means_tested_routing = modelled_phase_in   # managed migration still finishing in 2026/27
    s.do_local_run = true
    s.do_local_rent_scaling = true
    s.local_rent_relativities_file = INPUTS.rent_relativities
    s.export_full_results = true
    s.do_marginal_rates = false
    s.do_replacement_rates = false
    s.do_legal_aid = false
    s.do_indirect_tax_calculations = false
    s.requested_threads = 4
    # affordability (the aff_ columns) needs a poverty line known before the run;
    # with pl_first_sys / pl_current_sys it's skipped. Pre-computed is 60% of the
    # national model median, which is the right line for council figures too.
    s.poverty_line_source = pl_pre_computed
    return s
end

"One row per council: private renter affordability measures for the base 2026/27 system."
function prs_summary( settings, res, ccode )
    rows = NamedTuple[]
    for hno in 1:settings.num_households
        hh = FRSHouseholdGetter.get_household( hno )
        is_private_renter( hh.tenure ) || continue
        isassigned( res.full_results, 1, hno ) || continue
        hr = res.full_results[1, hno]
        # housing support actually paid: HB, DHP and the UC housing element (the UC award
        # is capped at the award itself, since tapering reduces UC as a whole)
        uc_housing = sum( min( bu.uc.housing_element, bu.income[universal_credit] ) for bu in hr.bus )
        hsupport = hr.income[housing_benefit] + hr.income[discretionary_housing_payment] + uc_housing
        # gross income excluding housing support, so rent-to-income ratios aren't
        # pushed down for claimants
        gross = sum( hr.income[i] for i in ALL_INCOMES if i != council_tax_reduction ) - hsupport
        on_hcs = hsupport > 0
        push!( rows, (
            w = hh.weight, rent = hh.gross_rent, gross = gross, net = hr.bhc_net_income,
            on_hcs = on_hcs,
            shortfall = on_hcs ? max( 0.0, hh.gross_rent - hr.housing.allowed_rent ) : 0.0 ))
    end
    d = DataFrame( rows )
    share = d.rent ./ max.( d.gross, 1.0 )
    hcs = d[d.on_hcs, :]
    return (
        ccode = ccode, council = WeightingData.LA_NAMES[ccode],
        sample = nrow( d ), prs_households = sum( d.w ),
        mean_rent_wk = mean( d.rent, Weights( d.w )),
        median_gross_wk = wmedian( d.gross, d.w ),
        median_net_bhc_wk = wmedian( d.net, d.w ),
        ons_style_ratio = mean( d.rent, Weights( d.w )) / wmedian( d.gross, d.w ),
        pct_over_30 = 100 * sum( d.w[share .> 0.30] ) / sum( d.w ),
        pct_over_40 = 100 * sum( d.w[share .> 0.40] ) / sum( d.w ),
        pct_on_uc_or_hb = 100 * sum( hcs.w ) / sum( d.w ),
        pct_hcs_with_lha_shortfall = nrow( hcs ) == 0 ? missing :
            100 * sum( hcs.w[hcs.shortfall .> 0] ) / sum( hcs.w ),
        mean_shortfall_wk = nrow( hcs ) == 0 ? missing : mean( hcs.shortfall, Weights( hcs.w )),
        effective_sample = sum( d.w )^2 / sum( d.w .^ 2 ))
end

"""
The standard affordability tables (all tenures) for one council, with the council
added and, on the ratio and residual tables, the effective sample size ( (Σw)²/Σw² )
of each group. Every council reweights the whole Scottish sample, so the raw count of
households is the same everywhere; the effective sample is what shows how thin it is.
"""
function council_affordability( hhf :: DataFrame, ccode )
    aff = affordability_summary( hhf; by = :tenure, weight = :weight )
    groups = Dict( "All" => trues( nrow( hhf )))
    for t in unique( hhf.tenure )
        groups[string(t)] = hhf.tenure .== t
    end
    function effective( g )
        w = hhf.weight[groups[g]]
        sum( w .^ 2 ) > 0 ? sum( w )^2 / sum( w .^ 2 ) : 0.0
    end
    function addcols( d )
        d = copy( d )
        insertcols!( d, 1, :ccode => fill( ccode, nrow( d )),
            :council => fill( WeightingData.LA_NAMES[ccode], nrow( d )))
        if :group in propertynames( d )
            d.effective_sample = effective.( d.group )
        end
        d
    end
    return (
        ratios = addcols( aff.ratios ),
        residuals = addcols( aff.residuals ),
        bands = Dict( col => addcols( b ) for (col, b) in aff.bands ))
end

function do_runs()
    settings = settings_2026_27()
    sys = get_default_system_for_fin_year( 2026; scotland = true )
    obs = Observable( Progress( settings.uuid, "", 0, 0, 0, 0 ))
    FRSHouseholdGetter.initialise( settings; reset = true )   # national weights; backs itself up
    out = NamedTuple[]
    affs = []
    for ccode in LA_CODES
        println( "council $(ccode): $(WeightingData.LA_NAMES[ccode])" )
        settings.ccode = ccode
        FRSHouseholdGetter.restore()                          # unscaled wages and rents
        FRSHouseholdGetter.set_local_weights_and_incomes!( settings; reset = false )
        res = do_one_run( settings, [sys], obs )
        push!( out, prs_summary( settings, res, ccode ))
        push!( affs, council_affordability( res.hh[1], ccode ))
    end
    mkpath( INPUTS.outdir )
    d = DataFrame( out )
    CSV.write( joinpath( INPUTS.outdir, "prs-affordability-by-council-2026-27.csv" ), d )
    # standard affordability measures, all tenures, stacked over councils
    # (cols = :union since not every council has every tenure in the sample)
    ratios = vcat( [a.ratios for a in affs]...; cols = :union )
    residuals = vcat( [a.residuals for a in affs]...; cols = :union )
    CSV.write( joinpath( INPUTS.outdir, "affordability-ratios-by-council-2026-27.csv" ), ratios )
    CSV.write( joinpath( INPUTS.outdir, "affordability-residuals-by-council-2026-27.csv" ), residuals )
    for col in keys( affs[1].bands )
        b = vcat( [a.bands[col] for a in affs]...; cols = :union )
        CSV.write( joinpath( INPUTS.outdir, "affordability-bands-$(col)-by-council-2026-27.csv" ), b )
    end
    return (; prs = d, ratios, residuals )
end

if abspath( PROGRAM_FILE ) == @__FILE__
    do_runs()
end
