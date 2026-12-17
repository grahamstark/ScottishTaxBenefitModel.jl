module STBOutput

using DataFrames
using PovertyAndInequalityMeasures
using CSV
using Format
using PrettyTables


using StatsBase
using ScottishTaxBenefitModel
using .Affordability: AffordabilityMeasures, AffordabilityStatus, afford_undefined,
    afford_cost_induced, afford_low_income, affordability_status, RESIDUAL_MEASURES
using .Definitions
using .Utils
using .Results: 
    BenefitUnitResult,
    HouseholdResult,
    OneLegalAidResult,
    LegalAidResult,
    IndividualResult,
    total,
    affordability_cost

using .Incomes
using .LegalAidOutput
using .ModelHousehold

using .FRSHouseholdGetter: 
    get_slot_for_household,
    get_people_slots_for_household,
    get_slot_for_person
    
using .RunSettings

using .SimplePovertyCounts: 
    GroupPoverty,
    calc_child_poverty

export 
    add_to_frames!,
    dump_frames,
    dump_summaries,
    fill_in_deciles_and_poverty!,
    hdiff,
    idiff,
    initialise_frames,
    irdiff,
    make_gain_lose,
    make_poverty_line,
    restore_frames,
    summarise_frames!,
    DUMP_FILE_DESCRIPTION

const DUMP_FILE_DESCRIPTION = 
"""
# Dump Directory Contents

* quantiles_xx.csv - data for Lorenz curves and the deciles graph;
* income_summary_1.csv - aggregate incomes by income type, broken down by tenure, hh type, etc.;
* income_summary_2.csv -
* short_income_summary.csv - condensed version of the income data.
* poverty-inequality-metrs-child-poverty.md - rather hard to read dump of poverty, etc. tables in Markdown format;
* gain-lose-by-xxx-yy-vs-1.csv - Gainers and losers tables (breakdown=xxx, system=yy);
* incomes-histogram-yy.csv - histogram of income for system yy, plus means, median, max, min
* metrs-histogram-yy.csv - likewise for Marginal Effective Tax Rates
* deciles-xx - deciles for system xx
* affordability-ratios-summary-xx.csv - housing costs as % of income: % with a cost, % with no income, medians, % over 30/50/100%, by tenure group (`settings.affordability_by`);
* affordability-residuals-summary-xx.csv - income left after housing costs relative to the AHC poverty line and/or the MIS: medians, % below it, split into cost induced and low income;
* affordability-bands-(measure)-xx.csv - histogram-like tables: % of households in each band, by tenure group (`settings.affordability_by`);
* sfc-behavioural_adjustments-xxx-vs-1.csv 

## Other Tables

If present, these contain micro level data and are probably not needed by you:

* bu_1.csv -  Benefit Level
* bu_2.csv -
* hh_1.csv - Household Level
* hh_2.csv -
* income_1.csv - micro level detailed incomes data -
* income_2.csv -
* indiv_1.csv - micro level individual demographics
* indiv_2.csv -

### Note: 

* the `_2` (and upwards) indicates results for the changed systems; `_1` is the base;
* `.csv` extension indicated tab- delimited format (can be imported into spreadsheets);
* `.md` are markdown files (can be imported into most word-processors);
* There may also be `.svg` files: these are images in Scalable Vector Graphic format.

"""

function make_household_results_frame( n :: Int ) :: DataFrame
    make_household_results_frame( Float64, n )
end

function make_household_results_frame( RT :: DataType, n :: Int ) :: DataFrame
    DataFrame(
        hid       = zeros( BigInt, n ),
        sequence  = zeros( Int, n ),
        data_year  = zeros( Int, n ),
        
        weight    = zeros(RT,n),
        weighted_people = zeros(RT,n),
        hh_type   = zeros( Int, n ),
        num_people = zeros( Int, n ),
        tenure    = fill( Missing_Tenure_Type, n ),
        region    = fill( Missing_Standard_Region, n ),
        decile = zeros( Int, n ),
        eq_scale_bhc = zeros(RT,n),
        eq_scale_ahc = zeros(RT,n),
        in_poverty = fill( false, n ),
        bhc_net_income = zeros(RT,n),
        ahc_net_income = zeros(RT,n),
        # eq_scale = zeros(RT,n),
        eq_bhc_net_income = zeros(RT,n),
        eq_ahc_net_income = zeros(RT,n), # etc.
        income_taxes = zeros(RT,n),
        means_tested_benefits = zeros(RT,n),
        other_benefits = zeros(RT,n),
        scottish_income_tax = zeros(RT,n),
        indirect_taxes = zeros(RT,n),

        # 
        aff_gross_rent_cost_income_ratio = fill(RT(NaN),n),
        aff_net_rent_cost_income_ratio = fill(RT(NaN),n),
        aff_gross_housing_costs_cost_income_ratio = fill(RT(NaN),n),
        aff_net_housing_costs_cost_income_ratio = fill(RT(NaN),n),        
        aff_gross_housing_costs_residual_income_level = fill(RT(NaN),n),
        aff_gross_housing_costs_mis_residual_level = fill(RT(NaN),n),
        mis_ahc = fill(RT(NaN),n),

        num_children = zeros(RT,n),
        # after num_children so `hdiff` doesn't try to subtract them
        aff_gross_housing_costs_residual_income_level_status = fill(afford_undefined,n),
        aff_gross_housing_costs_mis_residual_level_status = fill(afford_undefined,n),
        tenure_group = fill( Other_Tenure, n ))
end

function hdiff( df1 :: DataFrame, df2 :: DataFrame )
    p1 = index_of_field( df1, "bhc_net_income")
    p2 = index_of_field( df1, "num_children")-1
    return df_diff( df1, df2, p1, p2 )
end

function make_bu_results_frame( n :: Int ) :: DataFrame
    return make_bu_results_frame( Float64, n )
end

function make_bu_results_frame( RT :: DataType, n :: Int ) :: DataFrame
    DataFrame(
        hid       = zeros(BigInt,n),
        buno      = zeros( Int, n ),
        data_year = zeros( Int, n ),
        weight    = zeros(RT,n),
        bu_type   = zeros( Int, n ),
        tenure    = zeros( Int, n ),
        region    = zeros( Int, n ),
        decile = zeros( Int, n ),
        in_poverty = fill( false, n ),
        net_income = zeros(RT,n),
        
        income_taxes = zeros(RT,n),
        means_tested_benefits = zeros(RT,n),
        other_benefits = zeros(RT,n)
    )
end

function make_individual_results_frame( n :: Int ) :: DataFrame
    make_individual_results_frame( Float64, n )
end

"""
Frame with pid, hid, weight and one column per `Income`, named by the member
(e.g. `:dla_care`), in declaration order. (Was STBIncomes.create_incomes_dataframe.)
"""
function create_incomes_dataframe( RT :: DataType, n :: Int ) :: DataFrame
    d = DataFrame(
        pid  = zeros( BigInt, n ),
        hid = zeros( BigInt, n ),
        weight = zeros( RT, n ) )
    for i in instances( Income )
        d[!,Symbol(i)] = zeros(RT,n)
    end
    return d
end

# count of the aggregates added to the income_frame - total benefits and so on, plus 8 indirect fields
const EXTRA_INC_COLS = 31

function make_incomes_frame( RT :: DataType, n :: Int; id = 1 ) :: DataFrame
    frame :: DataFrame = create_incomes_dataframe( RT, n )
    # extra calculated fields
    frame.employers_ni = zeros( n )
    frame.scottish_income_tax = zeros( n ) # i.e. excluding savings & dividends
    frame.total_benefits = zeros( n ) 
    frame.legacy_mtbs  = zeros( n )
    frame.means_tested_bens = zeros( n )
    frame.non_means_tested_bens = zeros( n )
    frame.sickness_illness = zeros( n )    
    frame.scottish_benefits = zeros( n )    
    frame.pension_relief_at_source = zeros( n )
    frame.VED = zeros(n)
    frame.fuel_duty = zeros(n)
    frame.VAT = zeros(n)
    frame.excise_beer = zeros(n)
    frame.excise_cider = zeros(n)
    frame.excise_wine = zeros(n)
    frame.excise_tobacco = zeros(n)
    frame.total_indirect = zeros(n)
    frame.net_cost = zeros( n )
    frame.net_inc_indirect = zeros( n )

    # Various taxable income measures.
    frame.ni_class_4_se_income = zeros( n )
    frame.ni_class_1_primary_wage = zeros( n )
    frame.it_taxable_income  = zeros( n )
    frame.it_adjusted_net_income = zeros( n )
    frame.it_total_income  = zeros( n )
    frame.it_savings_income = zeros( n )
    frame.it_non_savings_income = zeros( n )
    frame.it_dividends_income = zeros( n )
    frame.it_savings_taxable = zeros( n )
    frame.it_non_savings_taxable = zeros( n )
    frame.it_dividends_taxable  = zeros( n )
    frame.it_pension_relief_at_source = zeros(n)

    # tax end bands 
    frame.it_dividend_band = zeros(Int,n) # kinda sorta - not normally expressed like this.
    frame.it_savings_band = zeros(Int,n)
    frame.it_non_savings_band = zeros(Int,n)
    frame.ni_class_1_primary_band = zeros(Int,n)
    frame.ni_class_1_secondary_band = zeros(Int,n)
    frame.ni_class_4_band = zeros(Int,n)


    # add some crosstab fields ... 
    frame.id = fill( id, n )
    frame.data_year = zeros( Int, n )
    frame.sex = fill(Missing_Sex,n)
    frame.ethnic_group = fill(Missing_Ethnic_Group,n)
    frame.is_child = fill( false, n )
    frame.age_band  = zeros(Int,n)
    frame.employment_status = fill(Missing_ILO_Employment,n)
    frame.tenure    = fill( Missing_Tenure_Type, n )
    frame.region    = fill( Missing_Standard_Region, n )
    frame.decile = zeros( Int, n )
    frame.in_poverty = fill( false, n )
    frame.council = fill( Symbol( "No_Council"), n)
    return frame
end

"""
Change in the numeric fields of incomes 
"""
function idiff( d1 :: DataFrame, d2 :: DataFrame )
    # the numeric fields are between "income_tax" and "id"
    p1 = index_of_field( d1, "income_tax" )
    p2 = index_of_field( d1, "id")-1
    return df_diff( d1, d2, p1, p2 )        
end


function make_individual_results_frame( RT :: DataType, n :: Int ) :: DataFrame
    DataFrame(
        hid = zeros(BigInt,n),
        pid = zeros(BigInt,n),
        data_year = zeros(Int,n),
        weight = zeros(RT,n),
        sex = fill(Missing_Sex,n),
        ethnic_group = fill(Missing_Ethnic_Group,n),
        is_child = fill( false, n ),
        age_band  = zeros(Int,n),
        employment_status = fill(Missing_ILO_Employment,n),
        # ... and so on

        eq_bhc_net_income = zeros(RT,n),
        eq_ahc_net_income = zeros(RT,n),
        bhc_net_income = zeros(RT,n),
        ahc_net_income = zeros(RT,n),

        income_taxes = zeros(RT,n),
        means_tested_benefits = zeros(RT,n),
        other_benefits = zeros(RT,n),
        decile = zeros( Int, n ),
        in_poverty = fill( false, n ),

        income_tax = zeros(RT,n),
        it_non_savings = zeros(RT,n),
        it_savings = zeros(RT,n),
        it_dividends = zeros(RT,n),
        it_pension_relief_at_source = zeros(RT,n),
        ni_above_lower_earnings_limit = fill( false, n ),
        ni_total_ni = zeros(RT,n),
        ni_class_1_primary = zeros(RT,n),
        ni_class_1_secondary = zeros(RT,n),
        ni_class_2  = zeros(RT,n),
        ni_class_3  = zeros(RT,n),
        ni_class_4  = zeros(RT,n),
        # these 2 are set to missing by default so we can easily skip children, oaps ..
        assumed_gross_wage = Vector{Union{Real,Missing}}(missing, n),         
        metr = Vector{Union{Real,Missing}}(missing, n),
        tax_credit = zeros(RT,n),
        replacement_rate = Vector{Union{Real,Missing}}(missing, n),

        sf12 = zeros( RT,n ),
        sf6 = zeros(RT, n ),
        has_mental_health_problem = fill( false, n ),
        qualys = zeros( RT, n ),
        life_expectancy = zeros(RT, n ))
end

function irdiff( d1 :: DataFrame, d2 :: DataFrame )
    # the numeric fields are between "income_tax" and "id"
    p1 = index_of_field( d1, "income_taxes" )
    p2 = size(d1)[2]
    return df_diff( d1, d2, p1, p2 )        
end

function initialise_frames( T::DataType, settings :: Settings, num_systems :: Integer  ) :: NamedTuple
    indiv = []
    bu = []
    hh = []
    income = []
    legalaid = nothing
    if settings.do_legal_aid
        legalaid = LegalAidOutput.AllLegalOutput(
            T; 
            num_systems=num_systems, 
            num_people=settings.num_people )
    end
    for s in 1:num_systems
        push!( indiv, make_individual_results_frame( T, settings.num_people ))
        push!( bu, make_bu_results_frame( T, settings.num_people )) # overstates but we don't actually know this at the start
        push!( hh, make_household_results_frame( T, settings.num_households ))
        push!( income, make_incomes_frame( T, settings.num_people )) # overstates but we don't actually know this at the start            
     end
    (; hh, bu, indiv, income, legalaid, behavioural_results=[] ) #, civil_legalaid_pers, civil_legalaid_bu, aa_legalaid_pers, aa_legalaid_bu )
end


function fill_hh_frame_row!( hr :: DataFrameRow, hh :: Household, hres :: HouseholdResult )
    nps =  num_people(hh)
    hr.hid = hh.hid
    hr.sequence = hh.sequence
    hr.weight = hh.weight
    hr.data_year = hh.data_year
    hr.weighted_people = hh.weight*nps
    hr.num_people = nps
    hr.hh_type = num_people( hh ) ## FIXME
    hr.tenure = hh.tenure
    hr.tenure_group = tenure_group( hh.tenure )
    hr.region = hh.region
    hr.decile = -1
    hr.eq_scale_bhc = hh.equivalence_scales.oecd_bhc
    hr.eq_scale_ahc = hh.equivalence_scales.oecd_ahc
    hr.income_taxes = isum(hres.income, INCOME_TAXES )
    hr.means_tested_benefits = isum( hres.income, MEANS_TESTED_BENS )
    hr.other_benefits = isum( hres.income, NON_MEANS_TESTED_BENS )
    hr.bhc_net_income = hres.bhc_net_income
    hr.ahc_net_income = hres.ahc_net_income
    # hr.eq_scale = hres.eq_scale
    hr.eq_bhc_net_income = hres.eq_bhc_net_income
    hr.eq_ahc_net_income = hres.eq_ahc_net_income
    hr.indirect_taxes = total( hres.indirect )

    hr.mis_ahc = hres.mis_ahc
    for (ak,av) in hres.affordability 
        for mk in instances(AffordabilityMeasures)
            key = Symbol( string(ak)*"_"*string(mk))
            # only the (item,measure) pairs that have a column, e.g. the
            # residual measures are only calculated for gross housing costs
            if hasproperty( hr, key )
                hr[key] = av[mk]
            end
            skey = Symbol( key, "_status" )
            if (mk in RESIDUAL_MEASURES) && hasproperty( hr, skey )
                hr[skey] = affordability_status( av[mk], affordability_cost( hres, hh, ak ))
            end
        end
    end

    hr.num_children = num_children( hh )
end


function fill_bu_frame_row!(
    br :: DataFrameRow,
    hh :: Household,
    bres :: BenefitUnitResult )

    # ...

end

"""
return decile and poverty state for the income contain in the row
"""
function get_decile_and_poverty_state( 
    settings :: Settings, 
    hr :: DataFrameRow, 
    poverty_line :: Real,
    decs :: Vector ) :: Tuple
    isym = income_measure_as_sym( settings.ineq_income_measure )
    inc = hr[isym]
    in_poverty = inc <= poverty_line
    for i in 1:10
        if inc <= decs[i]
            return (i, in_poverty)
        end
    end
    return (10,in_poverty) # FIXME temp hack for something wrong with deciles for LA Western Isles
    @assert false "Decile for $inc hid $(hr.hid) is out-of-range. inc = $inc deciles=$(decs)"
end

"""
Add a decile and in-poverty marker to each hh and personal record.
"""
function fill_in_deciles_and_poverty!( 
    frames :: NamedTuple, 
    settings :: Settings, 
    poverty_lines :: Vector,
    deciles :: Vector )
    ns = size( frames.indiv )[1] # num systems        
    for sysno in 1:ns
        decs = deciles[sysno][:,3]
        hh = frames.hh[sysno]
        nhh = size(hh)[1]
        indiv = frames.indiv[sysno]
        income = frames.income[sysno]
        poverty_line = poverty_lines[sysno]
        bu = frames.bu[sysno]
        for hno in 1:nhh
            onehh = hh[hno,:]
            if onehh.hid > 0 # e.g. skip NI
                # println( "onehh.hid $(onehh.hid)  onehh.data_year $(onehh.data_year)")
                (decile, in_poverty) = get_decile_and_poverty_state( 
                    settings, onehh, poverty_line, decs )
                onehh.in_poverty = in_poverty
                onehh.decile = decile
                onehh.in_poverty = in_poverty
                # faster than matching hid 
                pseqs = get_people_slots_for_household( onehh.hid, onehh.data_year )
                @assert length(pseqs) > 0
                for pseq in pseqs 
                    # indiv[indiv.hid .== onehh.hid,:]
                    pers = indiv[pseq,:]
                    @assert (pers.hid == onehh.hid) && (pers.data_year == onehh.data_year)
                    pers.in_poverty = in_poverty
                    pers.decile = decile
                    pers.eq_bhc_net_income = onehh.eq_bhc_net_income
                    pers.eq_ahc_net_income = onehh.eq_ahc_net_income
                end
            end # not ni, etc.
        end
    end
end

function summarise_inc_frame( incd :: DataFrame ) :: DataFrame
    nrows = 80
    out = make_incomes_frame(Float64, nrows)
    out.label = fill("",nrows)
    
    # labels
    out[1,:label]="Grant Total £p.a"
    out[2,:label]="Counts"
    row = 3
    for em in instances( ILO_Employment )
        out[row,:label]="$em - £p.a"
        row += 1
        out[row,:label]="$em - counts"
        row += 1
    end
    for em in instances( Tenure_Type )
        out[row,:label]="$em - £p.a"
        row += 1
        out[row,:label]="$em - counts"
        row += 1
    end
    for a in 1:17
        em = age_str(a)
        out[row,:label]="$em - £p.a"
        row += 1
        out[row,:label]="$em - counts"
        row += 1
    end

    col = 3
    # FIXME is there something subtly wrong with the weighting here?
    for i in 1:(INC_ARRAY_SIZE+EXTRA_INC_COLS)
        col += 1
        # println( "on column $col")
        out[1,col] = sum( WEEKS_PER_YEAR .* incd[:,col] .* incd[:,:weight] ) # £mn 
        out[2,col] = sum((incd[:,col] .> 0) .* incd[:,:weight]) # counts
        row = 3
        for em in instances( ILO_Employment )
            selected = incd.employment_status.==em
            out[row,col] = sum( WEEKS_PER_YEAR .* incd[selected,col] .* incd[selected,:weight] ) # £mn          
            row += 1
            out[row,col] = sum((incd[selected,col] .> 0) .* incd[selected,:weight]) # Counts
            row += 1
        end
        for em in instances( Tenure_Type )
            selected = incd.tenure .== em
            out[row,col] =sum(  WEEKS_PER_YEAR .* incd[selected,col] .* incd[selected,:weight] ) # £mn          
            row += 1                
            out[row,col] = sum((incd[selected,col] .> 0) .* incd[selected,:weight]) # Counts
            row += 1
        end
        for a in 1:17
            selected = incd.age_band .== a
            out[row,col] = sum( WEEKS_PER_YEAR .* incd[selected,col] .* incd[selected,:weight] ) # £mn          
            row += 1
            out[row,col] = sum((incd[selected,col] .> 0) .* incd[selected,:weight]) # Counts
            row += 1
        end                
    end    
    # note that the Count field for the next two is meaningless
    out.total_indirect = out.VED + out.fuel_duty + out.VAT + out.excise_beer + out.excise_cider + out.excise_wine + 
        out.excise_tobacco
    out.net_inc_indirect = out.net_cost - out.total_indirect # 
    select!(out, Not([:pid,:hid,:weight])) # clear out pids 
    return out
end


const TAXABLE_INCOME_MEASURES = [
    :ni_class_4_se_income,
    :ni_class_1_primary_wage,
    :it_taxable_income,
    :it_adjusted_net_income,
    :it_total_income,
    :it_savings_income,
    :it_non_savings_income,
    :it_dividends_income,
    :it_savings_taxable,
    :it_non_savings_taxable,
    :it_dividends_taxable ]


export TAXABLE_INCOME_MEASURES

function fill_inc_frame_row!( 
    ir :: DataFrameRow, 
    hh :: Household,
    pers :: Person,
    pres :: IndividualResult,
    from_child_record :: Bool )
    # println( names(ir))
    ir.pid = pers.pid
    ir.hid = hh.hid
    ir.weight = hh.weight
    for i in instances( Income )
        ir[Symbol(i)] = pres.income[i]
    end
    # some aggregate income fields    
    # ir.income_tax -=  pres.it.pension_relief_at_source   
    ir.employers_ni = pres.ni.class_1_secondary
    
    ## FIXME the pension_relief thing might not be quite right
    ir.scottish_income_tax = pres.it.non_savings_tax + pres.it.property_tax  # - pres.it.pension_relief_at_source

    ir.total_benefits = isum( pres.income, BENEFITS ) 
    ir.legacy_mtbs  = isum( pres.income, LEGACY_MTBS )
    ir.means_tested_bens = isum( pres.income, MEANS_TESTED_BENS )
    ir.non_means_tested_bens  = isum( pres.income, NON_MEANS_TESTED_BENS )
    ir.sickness_illness = isum( pres.income, SICKNESS_ILLNESS )
    ir.scottish_benefits = isum( pres.income, SCOTTISH_BENEFITS )
    ir.pension_relief_at_source = pres.it.pension_relief_at_source
    
    # Various taxable income measures.
    ir.ni_class_4_se_income = pres.ni.class_4_se_income
    ir.ni_class_1_primary_wage = pres.ni.class_1_primary_wage
    ir.it_taxable_income  = pres.it.taxable_income
    ir.it_adjusted_net_income = pres.it.adjusted_net_income
    ir.it_total_income  = pres.it.total_income
    ir.it_savings_income = pres.it.savings_income
    ir.it_dividends_income = pres.it.dividends_income
    ir.it_non_savings_income = pres.it.non_savings_income
    ir.it_savings_taxable = pres.it.savings_taxable
    ir.it_non_savings_taxable = pres.it.non_savings_taxable
    ir.it_dividends_taxable  = pres.it.dividends_taxable 
    ir.it_pension_relief_at_source = ir.pension_relief_at_source

    ir.it_dividend_band = pres.it.dividend_band
    ir.it_savings_band = pres.it.savings_band
    ir.it_non_savings_band = pres.it.non_savings_band
    ir.ni_class_1_primary_band = pres.ni.class_1_primary_band
    ir.ni_class_1_secondary_band = pres.ni.class_1_secondary_band
    ir.ni_class_4_band = pres.ni.class_4_band

    ir.tenure = hh.tenure
    ir.data_year = hh.data_year
    ir.region = hh.region
    ir.decile = -1
    ir.council = hh.council
    ir.employment_status = pers.employment_status
    ir.age_band = age_range( pers.age )
    ir.is_child = from_child_record
    ir.employers_ni = pres.ni.class_1_secondary
    ir.net_cost = isum( pres.income, NET_COST )
end

function fill_pers_frame_row!(
    pr :: DataFrameRow,
    hh :: Household,
    pers :: Person,
    hres :: HouseholdResult,
    pres :: IndividualResult,
    from_child_record :: Bool )
    pr.hid = hh.hid
    pr.pid = pers.pid
    pr.data_year = hh.data_year
    pr.weight = hh.weight
    pr.sex = pers.sex
    pr.age_band  = age_range( pers.age )
    pr.employment_status = pers.employment_status
    pr.ethnic_group = pers.ethnic_group
    pr.is_child = from_child_record
    # hh level memo items
    pr.bhc_net_income = hres.bhc_net_income
    pr.ahc_net_income = hres.ahc_net_income
    # hr.eq_scale = hres.eq_scale
    pr.eq_bhc_net_income = hres.eq_bhc_net_income
    pr.eq_ahc_net_income = hres.eq_ahc_net_income

    pr.income_taxes = isum( pres.income, INCOME_TAXES)
    pr.means_tested_benefits = isum( pres.income, MEANS_TESTED_BENS )
    pr.other_benefits = isum( pres.income, NON_MEANS_TESTED_BENS )

    pr.income_tax = pres.income[income_tax]
    pr.it_non_savings = pres.it.non_savings_tax
    pr.it_savings = pres.it.savings_tax
    pr.it_dividends = pres.it.dividends_tax
    pr.it_pension_relief_at_source = pres.it.pension_relief_at_source

    pr.ni_above_lower_earnings_limit = pres.ni.above_lower_earnings_limit
    pr.ni_total_ni = pres.income[national_insurance]
    pr.ni_class_1_primary = pres.ni.class_1_primary
    pr.ni_class_1_secondary = pres.ni.class_1_secondary
    pr.ni_class_2  = pres.ni.class_2
    pr.ni_class_3  = pres.ni.class_3
    pr.ni_class_4  = pres.ni.class_4
    pr.assumed_gross_wage = pres.ni.assumed_gross_wage
    if pres.metr != SKIPPED_CALCULATION # missing indicator - keep underyling value at 'missing' otherwise.
        pr.metr = pres.metr
    end
    pr.replacement_rate = pres.replacement_rate        
end

#
# fill the rows in the output dataframes for this hhld
#
function add_to_frames!(
    settings :: Settings,
    frames :: NamedTuple,
    hh     :: Household,
    hres   :: HouseholdResult,
    sysno  :: Integer,
    num_systems :: Integer  )
    hfno = get_slot_for_household( hh.hid, hh.data_year )
    #=
    if hh.hid < 20
        println( "adding hh $(hh.hid) sysno=$sysno")
    end
    =#
    fill_hh_frame_row!( 
        frames.hh[sysno][hfno, :], hh, hres)
    nbus = length(hres.bus)
    np = length( hh.people )
    bus = get_benefit_units( hh )
    npp = 0
    for buno in 1:nbus
        bup = 0
        for( pid, pers ) in bus[buno].people
            npp += 1
            bup += 1
            pfno = get_slot_for_person( pid, hh.data_year )
            #=
            if hh.hid < 0
                println( "pid=$pid data_year=$(hh.data_year) pfno=$pfno sysno=$sysno")
            end
            =#
            @assert pfno > 0 "pfno non-positive for pid=$pid data_year=$(hh.data_year) pfno=$pnfo"
            # pfbu += 1
            from_child_record = pid in bus[buno].children
            incrow = frames.income[sysno][pfno,:]
            fill_pers_frame_row!(
                frames.indiv[sysno][pfno,:],
                hh,
                pers,
                hres,
                hres.bus[buno].pers[pid],
                from_child_record )
            fill_inc_frame_row!(
                incrow,
                hh,
                pers,
                hres.bus[buno].pers[pid],
                from_child_record )
            if pers.is_hrp # record VAT etc. once per hh
                incrow.VED = hres.indirect.VED 
                incrow.fuel_duty = hres.indirect.fuel_duty
                incrow.VAT = hres.indirect.VAT
                incrow.excise_beer = hres.indirect.excise_beer
                incrow.excise_cider = hres.indirect.excise_cider
                incrow.excise_wine = hres.indirect.excise_wine
                incrow.excise_tobacco = hres.indirect.excise_tobacco        
            end
        end # person loop
    end # bu loop

    @assert np == npp "not all people allocated; actual people=$np allocated people $npp"
    if settings.do_legal_aid
        LegalAidOutput.add_to_frames!( frames.legalaid, settings, hh, hres, sysno )
    end
end

"""
got to be a better way...
"""
function income_measure_as_sym( i :: IneqIncomeMeasure)::Symbol
    return if i == bhc_net_income
        :bhc_net_income
    elseif i == ahc_net_income
        :ahc_net_income
    elseif i == eq_ahc_net_income
        :eq_ahc_net_income
    elseif i == eq_bhc_net_income
        :eq_bhc_net_income
    end   
end

function eq_income_measure( i :: IneqIncomeMeasure )
    return i in [bhc_net_income, eq_bhc_net_income ] ? eq_bhc_net_income : eq_ahc_net_income
end

"""
fixme: convert to array 0.4,0.6,0.8 ... deep std near ...
"""
function make_poverty_line( hhs :: DataFrame, settings :: Settings ) :: Real
    income = income_measure_as_sym( settings.ineq_income_measure )
    deciles = PovertyAndInequalityMeasures.binify( hhs, 10; weightcol=:weighted_people, incomecol=income )
    return deciles[5,3]*0.6
end

const GL_COLNAMES = [
    "Lose £10.01+",
    "Lose £1.01-£10",
    "No Change",
    "Gain £1.01-£10",
    "Gain £10.01+"
] 

function gl( vf :: Number ) :: String
    v = round(vf; digits=2)
    return if v <= -10.01
        GL_COLNAMES[1]
    elseif v <= -1.01
        GL_COLNAMES[2]
    elseif v >= 10.01
        GL_COLNAMES[5]
    elseif v >= 1.01
        GL_COLNAMES[4]
    else
        GL_COLNAMES[3]
    end
end

vmean(x,y) = mean(x,Weights(y))
pmean(x,weight,count) = mean(x,Weights(weight.*count))


"""
In-place add a totals row and a population column to a gain/lose table (see below).
FIXME are pct_change and avchange totals consistent? - we use weighted values of the cols
"""
function add_totals_to_gl!( gld :: AbstractDataFrame )
    nrows,ncols = size(gld)
    # 1st row is sometimes and enum or int - coerce into String
    gld[!,1] = string.(gld[!,1])
    v = ["Totals",zeros( ncols-1)...]
    for c in 2:ncols-4
        v[c] = sum( gld[!,c])
    end
    tt = sum( gld.total_transfer )
    tp = sum( gld.population )
    v[ncols-2] = mean( gld.avch, Weights( gld.population )) # avch = 1000000*tt/(tp*WEEKS_PER_YEAR)
    v[ncols-3] = tp
    v[ncols-1] = mean( gld.pct_change, Weights( gld.population ))
    v[ncols] = tt
    push!( gld, v )
end


"""
Convoluted approach to making an IFS style Gain-Lose table
@param dhh - a little frame with a bunch of categories and a net-income field (change)
@param col - which of the symbols to build a gl table from.
@return gl table and gl examples as dataframes.
TODO: don't hardwire `data_year` and `hid` as ID columns for examples.
"""
function one_gain_lose( dhh :: DataFrame, col :: Symbol ) :: Tuple{DataFrame,DataFrame}
    # add a column of strings - "Lose over £10" and so on - from the 'change' column
    max_examples = 5000
    examples = DataFrame(
        data_year = zeros( Int, max_examples ),
        hid = zeros( BigInt, max_examples ),
        colval = fill( "", max_examples ),
        rowval = fill( "", max_examples )
    )
    # fill out examples as a dataframe
    nexamples = 0
    dhh.gainlose = gl.(dhh.change)
    for colval in GL_COLNAMES # levels( dhh.gainlose )
        for rowval in sort(levels( dhh[!,col ]))
            subset = dhh[ (dhh[!,col] .== rowval) .& (dhh[!,:gainlose] .== colval),:]
            # this next bit collects at most NUM_EXAMPLES of hhlds with (e.g.) colval='No Change'
            # and row val = "Decile 1", and so on, and appends their details to the `examples` 
            # dataframe.
            ncaserows,ncasecols = size(subset)
            if ncaserows > 0
                nsamples = min(ncaserows,MAX_EXAMPLES)
                # sample nsamples examples 
                subset = subset[sample(1:ncaserows,nsamples,replace=false),:]
                for r in eachrow(subset)
                    nexamples += 1
                    ex = examples[nexamples,:]
                    ex.data_year = r.data_year
                    ex.hid = r.hid
                    ex.colval = colval
                    ex.rowval = string(rowval)
                end
            end
        end
    end
    examples = examples[1:nexamples,:]
    # group by some column (decile, tenure, etc) and then 
    ghh = combine(groupby( dhh, [col,:gainlose] ),(:weighted_people=>sum))
    colnames = [String(col), GL_COLNAMES...]
    vhh = unstack( ghh, :gainlose, :weighted_people_sum )
    n = size( vhh )[1]
    missn = setdiff( colnames, names(vhh))
    for m in missn
        vhh[:,m] = zeros(n)
    end
    ns = Symbol.(colnames)
    select!( sort!(vhh, col), ns... )
    # average change table, grouped by col 
    # FIXME refactor to get rid of using weighted_xx cols
    gavch = combine( groupby( dhh, [col]),
        (:people_weighted_change=>sum), # changes in selected income var * hhweight * people count
        (:weighted_people=>sum), # hh weight * people count
        (:weight=>sum),          # sum of hh weights
        (:weighted_bhc_change=>sum ),
        (:weighted_pre_income=>sum ),
        ([:pct_change,:weight,:hh_type]=>pmean=>:pct_change), # hhtype here is just the count of people
        (:people_weighted_pre_income=>sum ),
        (:people_weighted_post_income=>sum ),
        (:weighted_post_income=>sum ))     # sum of bhc changes
    # gavch.avch = gavch.people_weighted_change_sum ./ gavch.weighted_people_sum # => average change for each group per person
    gavch.total_transfer = WEEKS_PER_YEAR.*gavch.weighted_bhc_change_sum./1_000_000 # total moved to/from that group
    gavch.avch = (gavch.people_weighted_post_income_sum .- gavch.people_weighted_pre_income_sum) ./ gavch.weighted_people_sum # => average change for each group per person
    gavch.pct_change = 100.0 .* ((gavch.people_weighted_post_income_sum .- gavch.people_weighted_pre_income_sum)./gavch.people_weighted_pre_income_sum)
    # gavch.pct_change = 100.0 .* ((gavch.weighted_post_income_sum .- gavch.weighted_pre_income_sum)./gavch.weighted_pre_income_sum)
    # ... put av changes in the right order
    sort!( gavch, col )
    vhh.population = gavch.weighted_people_sum
    vhh.avch = gavch.avch
    vhh.pct_change = gavch.pct_change
    vhh.total_transfer = gavch.total_transfer
    # remove missing: Do we need this?
    glf = coalesce.( vhh, 0.0)
    add_totals_to_gl!( glf )
    # add an average change column
    colstr = pretty(string(col))
    metadata!( glf, "caption", "Table of Gainers and Losers by $colstr - Counts of Individuals."; style=:note)
    colmetadata!( glf, :pct_change,"label", "% Change In Income."; style=:note)
    colmetadata!( glf, :avch,"label", "Average Change In £s pw."; style=:note)
    colmetadata!( glf, :total_transfer,"label", "Total Transfer to/from this group."; style=:note)
    return glf, examples
end

@enum PctDirection by_row by_col by_totals
export PctDirection, by_row, by_col, by_totals

"""
Generate 6x6 matrix of movements in and out of 
[ 0.3, 0.4, 0.6, 0.8, 1 ] x median income (plus tot r/c)
(using settings.ineq_income_measure).
"""
function make_povtrans_matrix( 
    indiv1::DataFrame,
    indiv2::DataFrame,
    settings :: Settings )::Matrix

    function pstate( m, povs )::Int
        i = 0
        for p in povs
            i += 1
            if m <= p
                return i
            end
        end
        return i+1
    end

    @assert size(indiv1) == size(indiv2)
    @assert indiv1.weight ≈ indiv2.weight
    nrows, ncols = size( indiv1 )
    trans = zeros(6,6)
    isym = income_measure_as_sym( settings.ineq_income_measure )
    inc1 = indiv1[!,isym]
    inc2 = indiv2[!,isym]
    med1 = median(inc1, Weights(indiv1.weight ))
    povs = med1 .* [ 0.3, 0.4, 0.6, 0.8 ]
    @show povs
    for r in 1:nrows
        weight = indiv1[r,:weight]
        p1 = pstate(inc1[r], povs)
        p2 = pstate(inc2[r], povs)
        trans[p1,p2] += weight
        trans[p1,6]+= weight
        trans[6,p2]+= weight
        trans[6,6]+= weight
    end
    return trans
end

const GL_MIN = 1.01
const MAX_EXAMPLES = 50


function pct_change( post::Number, pre::Number)::Number
    den = if ! (pre ≈ 0)
        pre
    elseif ! (post ≈ 0)
        post
    else
        1.0
    end
    return 100*(post-pre)/den
end

function make_gain_lose( ;
    posthh :: DataFrame,
    prehh  :: DataFrame,
    incomes_col :: Symbol ) :: NamedTuple

    # FIXME refactor this, since the sums above can cope with summing using the weights column:
    # e.g this from FarmSim:
    # ghh = combine( groupby( dhh, [breakdown,:gainlose] ),:weight=>sum)
    dhh = DataFrame( 
        hid = prehh.hid,
        data_year  = prehh.data_year,
        weighted_people = prehh.weighted_people,
        weight = prehh.weight,
        weighted_bhc_change = prehh.weight.*(posthh.bhc_net_income - prehh.bhc_net_income), # actual incomes change
        tenure = prehh.tenure, 
        region = prehh.region,
        decile = prehh.decile,
        hh_type = prehh.hh_type,
        num_children = Int.(prehh.num_children),            
        in_poverty = prehh.in_poverty,
        change = posthh[:, incomes_col] - prehh[:,incomes_col],
        pre_income = prehh[:,incomes_col],
        post_income = posthh[:,incomes_col],
        pct_change = pct_change.( posthh[:,incomes_col], prehh[:,incomes_col] ),
        weighted_pre_income = prehh.weight.*prehh[:,incomes_col],
        weighted_post_income = prehh.weight.*posthh[:,incomes_col],
        people_weighted_pre_income = prehh.weighted_people.*prehh[:,incomes_col],
        people_weighted_post_income = prehh.weighted_people.*posthh[:,incomes_col] )
    dhh.people_weighted_change = (dhh.change .* dhh.weighted_people) # for average gains 
    ten_gl, ten_examples = one_gain_lose( dhh, :tenure )
    dec_gl, dec_examples = one_gain_lose( dhh, :decile )
    children_gl, children_examples  = one_gain_lose( dhh, :num_children )
    hhtype_gl, hhtype_examples = one_gain_lose( dhh, :hh_type )
    reg_gl, reg_examples = one_gain_lose( dhh, :region )
    # FIXME this is vvv problematic
    poverty_gl, poverty_examples = one_gain_lose( dhh, :in_poverty )
    # some overall changes - easier way?
    gainers = sum( dhh[dhh.change .>= GL_MIN, :weighted_people] )
    losers = sum( dhh[dhh.change .<= -GL_MIN, :weighted_people] )
    # sample gain/lose
    ex_gainers = Array{OneIndex}(undef,MAX_EXAMPLES)
    n_gainers = 0
    ex_losers = Array{OneIndex}(undef,MAX_EXAMPLES)
    n_losers = 0
    ex_ncs  = Array{OneIndex}(undef,MAX_EXAMPLES)
    n_ncs = 0
    for i in eachrow( dhh )
        if (i.change > GL_MIN) && (n_gainers < MAX_EXAMPLES)
            n_gainers += 1
            ex_gainers[n_gainers] = OneIndex( i.hid, i.data_year ) 
        elseif (i.change < -GL_MIN) && (n_losers < MAX_EXAMPLES)
            n_losers += 1
            ex_losers[n_losers] = OneIndex( i.hid, i.data_year ) 
        elseif ( -GL_MIN <= i.change <= GL_MIN ) && (n_ncs < MAX_EXAMPLES )
            n_ncs += 1
            ex_ncs[n_ncs] = OneIndex( i.hid, i.data_year ) 
        end
    end

    popn = sum( dhh.weighted_people )
    nc = popn - gainers - losers
    return (;
        ten_gl, 
        dec_gl,
        children_gl,
        hhtype_gl,    
        reg_gl, # careful for Scotland only   
        poverty_gl,
        ten_examples, 
        dec_examples,
        children_examples,
        hhtype_examples,    
        reg_examples, # careful for Scotland only   
        poverty_examples,

        ex_gainers=ex_gainers[1:n_gainers], 
        ex_losers=ex_losers[1:n_losers],
        ex_ncs=ex_ncs[1:n_ncs], 
        gainers=gainers, 
        losers=losers,
        nc=nc, 
        popn = popn)
end

function trans_mat_to_df( m :: Matrix, labels :: Vector ) :: DataFrame
    df = DataFrame( m, labels )
    insertcols!(df,1,""=>METR_TABLE_BREAK_LABELS)
    return df
end

"""
Produce data for Metrs as a bar chart, plus mean, median, transmat (MR Transition Matrix)
transmat has pre in rows and post in cols

* indiv_pre - the individual level output DF (including children, pensioners who are removed here) - for crosstab only;
* indiv_post - the individual level output DF (including children, pensioners who are removed here);
* breaks - see `METR_TABLE_BREAKS` above
* return: max, min, median, mean, histogram for `ìndiv_pre`,
    - `transmat_histogram` transitions histogram and matrix for pre vs post;
    - `transmat` weights part of histogram with row/column totals added;
    - `transmat_df` transmat cast as dataframe

"""
function metrs_to_hist( indiv_pre::DataFrame, indiv_post::DataFrame; breaks=METR_TABLE_BREAKS, labels=METR_TABLE_BREAK_LABELS ) :: NamedTuple
    # these 5 convoluted lines make this draw only
    # over the non-missing (children, retired excluded from MR calcutatioin, but working age non-employed are in)
    p = union( collect(keys(skipmissing( indiv_pre.metr ))), collect(keys(skipmissing( indiv_post.metr ))))
    indpre = indiv_pre[p,[:metr, :weight]] # just non missing
    indpre.metr = Float64.(indpre.metr) # median doesn't like union{missing,..}
    indpost = indiv_post[p,[:metr, :weight]] # just non missing
    indpost.metr = Float64.(indpost.metr) # median doesn't like union{missing,..}
    # so .. <=0, >0 <=10, >10<=20 and so on
    # skip near-infinite mrs mwhen averaging
    maxmtr = maximum(indpost.metr)
    minmtr = minimum(indpost.metr)
    sensible = indpost[(abs.(indpost.metr) .< 200),:] # cut infinite MRs for means - keep in for the transition matrix
    m = zeros(0,0)
    m_df = DataFrame()
    if size(sensible)[1] > 0
        medmtr = median( sensible.metr, Weights(sensible.weight))
        meanmtr = mean( sensible.metr, Weights(sensible.weight))
        hist = fit( Histogram, indpost.metr, Weights( indpost.weight ), breaks, closed=:left )
        # Same but in 2d pre- post : see Historgram in StatsBase documentation.

        m, row_levs, col_levs, examples = make_crosstab( indiv_pre.metr_band, indiv_post.metr_band; weights=Weights(indiv_pre.weight), max_examples = 3)
        @show m labels row_levs
        #=
        transmat = fit( Histogram, (indpre.metr,indpost.metr), Weights( indpost.weight ), (breaks, breaks), closed=:left )
        # add row & col totals to transitions matrix
        m = transmat.weights
        m = hcat(m,sum(m,dims=2))
        m = vcat(m,sum(m,dims=1))
        # idiot check I've got dimensions right
        @assert m[end,1:end-1] ≈ hist.weights "hist.weights $(hist.weights)  ≈ m col totals $(m[end,1:end-1])"
        =#
        m_df = trans_mat_to_df( m, labels )
    end
    return ( max=maxmtr, min=minmtr, median=medmtr, mean=meanmtr, hist=hist, transmat_histogram = nothing, transmat=m, transmat_df=m_df, examples )
end


"""
Produce data for HBAI graph clone: hist in £10 blocks, median, truncated at [0,2000).
FIXME near dup of metrs_to_hist - just pass in ranges to common function? 
FIXME inconsistent call from the other summary tables.
minr and maxr are from HBAI diagram
"""
function incomes_to_hist( 
    hh :: DataFrame; 
    income_measure=:eq_bhc_net_income, 
    minr=0.0,
    maxr=2500.0,
    bandwidth=10 )::NamedTuple
    incs = deepcopy(hh[:,income_measure])
    # constrain the graph as in HBAI    
    incs = max.( incs, minr)
    incs = min.( incs, maxr)
    maxinc = maximum(incs)
    mininc = minimum(incs)
    medinc = median( incs, Weights(hh.weighted_people))
    meaninc = mean( incs, Weights(hh.weighted_people))
    @show medinc meaninc
    ranges = collect( minr:bandwidth:maxr )
    push!( ranges,Inf)
    hist = fit( Histogram, incs, Weights( hh.weighted_people ), ranges, closed=:left )
    # check I've understood fit(Hist correctly ..
    @assert hist.weights[1] ≈ sum( hh.weighted_people[ incs .< hist.edges[1][2] ]) "$(hist.weights[1]) ≈ $(sum( hh.weighted_people[ incs .<= minr ])) $hist"
    @assert hist.weights[end] ≈ sum( hh.weighted_people[ incs .>= maxr ]) "$(hist.weights[end]) ≈ $(sum( hh.weighted_people[ incs .>= maxr ])) $hist"
    return ( max=maxinc, min=mininc, median=medinc, mean=meaninc, hist=hist )
end

"""
HBAI-like historgram of some individual-level income measure.
Histogram is from StatsBase.fit.
Return a tuple with min,max,mean,median, and the histogram.
FIXME change so it's general with `incomes_to_hist` above.
FIXME minr,maxr,bandwidth to RunSettings.jl
"""
function indiv_incomes_to_hist( 
    incsf :: DataFrame; 
    income_measure::Symbol, 
    minr=0.0,
    maxr=2500.0,
    bandwidth=10 )::NamedTuple
    incs = deepcopy(incsf[:,income_measure])
    weights = Weights(incsf.weight)
    # constrain the graph as in HBAI    
    incs = max.( incs, minr)
    incs = min.( incs, maxr)
    maxinc = maximum(incs)
    mininc = minimum(incs)
    medinc = median( incs, weights )
    meaninc = mean( incs, weights)
    @show medinc meaninc
    ranges = collect( minr:bandwidth:maxr )
    push!( ranges,Inf)
    hist = fit( Histogram, incs, weights, ranges, closed=:left )
    # check I've understood fit(Hist correctly ..
    @assert hist.weights[1] ≈ sum( weights[ incs .< hist.edges[1][2] ]) "$(hist.weights[1]) ≈ $(sum( weights[ incs .<= minr ])) $hist"
    @assert hist.weights[end] ≈ sum( weights[ incs .>= maxr ]) "$(hist.weights[end]) ≈ $(sum( weights[ incs .>= maxr ])) $hist"
    return ( max=maxinc, min=mininc, median=medinc, mean=meaninc, hist=hist )
end

function make_taxable_income_hists( incsf :: DataFrame )::Dict{Symbol,NamedTuple}
    d = Dict{Symbol,NamedTuple}()
    for measure in TAXABLE_INCOME_MEASURES
        d[measure] = indiv_incomes_to_hist( incsf, income_measure=measure )
    end
    return d
end

"""
Dump out histogram, means, etc. as 2-col delimited data. 
`incs` one of the named tuples created by `incomes_to_hist` or `metrs_to_hist`
"""
function write_hist( filename::String, incs::NamedTuple; delim='\t')
    d = DataFrame( 
        edges_upper_limit=incs.hist.edges[1][2:end], 
        population=incs.hist.weights )
    # add stats at bottom
    push!(d, ["mean", incs.mean]; promote=true ) # since col1 is float only otherwise
    push!(d, ["median", incs.median])
    push!(d, ["min", incs.min])
    push!(d, ["max", incs.max])
    CSV.write( filename, d; delim=delim )
end

"""
Convert our incomes histogram into a dataframe. Mainly so we can serialise into json
a bit better as JSON3 does a good job with dataframes and not so good with multidimensional
arrays.
"""
function income_hists_to_df( incs :: Vector )::DataFrame
    # 'Any' so we can add strings at the bottom
    v = Any[copy(incs[1].hist.edges[1][2:end])... ]
    push!(v,"mean" ) 
    push!(v,"median")
    push!(v,"min")
    push!(v,"max")
    d = DataFrame( edges_upper_limit=v )        
    n = length(incs)
    for i in 1:n
        v = copy( incs[i].hist.weights )
        push!(v,incs[i].mean )
        push!(v,incs[i].median)
        push!(v,incs[i].min)
        push!(v,incs[i].max)
        sy = Symbol( "population_$i")
        d[!,sy] = v
    end
    return d
end

"""
FIXME copy of `income_hists_to_df
"""
function metrs_to_df( metrs :: Vector )::DataFrame
    # 'Any' so we can add strings at the bottom
    v = Any[copy(metrs[1].hist.edges[1][2:end])... ]
    push!(v,"mean" )
    push!(v,"median")
    push!(v,"min")
    push!(v,"max")
    d = DataFrame( edges_upper_limit=v )
    n = length(metrs)
    for i in 1:n
        v = copy( metrs[i].hist.weights )
        push!(v,metrs[i].mean )
        push!(v,metrs[i].median)
        push!(v,metrs[i].min)
        push!(v,metrs[i].max)
        sy = Symbol( "population_$i")
        d[!,sy] = v
    end
    return d
end

"""
Overall summary table made from summary.income_summary tables, with 1 being the base.
Transpose the 1st three rows of that table. Assumes there's a col `label` at the end
and that the totals are in the 1st 3 rows. This will break badly
if the format of the income_summary tables changes. 
FIXME Note atm this doesn't work meaningfully with > 2 systems.
"""
function make_short_cost_summary( income_summaries :: Vector )::DataFrame 
    cost_summaries = []
    # There's an `id` field right after the data rows, so...
    last_data_row = findfirst(x->x=="id",names(income_summaries[1]))-1 # label is a col at the end.        
    i = 0
    for s in income_summaries # round each income table
        i+=1
        # Take 1st 3 cols of the 1st transposed matrix, inc labels, and just 2:3 (with the numbers) for the subsequent ones.
        start_col = i == 1 ? 1 : 2 
        summary = permutedims(s,:label,makeunique=true)[1:last_data_row,start_col:3]
        # 1st number col is money amounts in £s pa
        summary[!,end-1] ./= 1_000_000 # costs in £m
        # .. second is counts.
        summary[!,end] ./= 1_000 # counts in 000s
        push!(cost_summaries, summary)
    end
    # Make into one big dataframe.
    costsummary = hcat( cost_summaries..., makeunique=true )
    nrows,ncols = size(costsummary)
    # Make labels on LHS look nice.
    costsummary[!,1] = pretty.(costsummary[!,1])
    metadata!(costsummary, "caption", "Total Costs (£m pa) and Caseloads (1000s)")
    colmetadata!( costsummary, 1,"label", "Item",)
    colmetadata!( costsummary, 2,"label", "Before - £mn p.a.",)
    colmetadata!( costsummary, 3,"label", "Before - 000s",)
    if ncols > 3 #  check we actually have a post system
        colmetadata!( costsummary, 4,"label", "After - £mn p.a.",)
        colmetadata!( costsummary, 5,"label", "After - 000s",)
    end
    return costsummary
end

const V_SHORT_COST_ITEMS = pretty.([
    :income_tax,
    :national_insurance,
    :employers_ni,
    :scottish_income_tax,
    :total_benefits,
    :means_tested_bens,
    :universal_credit,
    :non_means_tested_bens,
    :sickness_illness,
    :scottish_benefits])
const V_SHORT_COST_LABELS = [
    "Total Income Tax",
    "Employee's National Insurance",
    "Employer's National Insurance",
    "Scottish Income Tax",
    "Total Benefit Spending",
    "All Means Tested Benefits",
    "Universal Credit",
    "Non Means Tested Benefits",
    "Disability, Sickness-Related Benefits",
    "Scottish Benefits" ]

"""
3 cols: pre, post, change
"""
function make_very_short_cost_summary( 
    cost_summary :: DataFrame, 
    cost_items, 
    cost_labels )::DataFrame
    n = length(cost_items)
    nrows,ncols = size(cost_summary)
    d = DataFrame( item=cost_labels, pre=zeros(n), post=zeros(n), change=zeros(n))
    for i in 1:n
        p = cost_summary.label .== cost_items[i]
        row = cost_summary[p,:][1,:]
        d.pre[i] = row[2]
        if ncols > 3 # idiot check sys2 results exist
            d.post[i] = row[4]
            d.change[i] = d.post[i] - d.pre[i]
        end
    end
    metadata!( d, "caption", "Total Costs (£m pa)")
    colmetadata!( d, 1,"label", "Item",)
    colmetadata!( d, 2,"label", "Before - £m pa",)
    colmetadata!( d, 3,"label", "After - £m pa",)
    return d
end

"""
return tuple with goodies. All raw numbers.
"""
function make_headline_figures( 
    income_summary1 :: DataFrame,
    income_summary2 :: DataFrame,
    inequality1 :: InequalityMeasures,
    inequality2 :: InequalityMeasures,
    poverty1 :: PovertyMeasures,
    poverty2 :: PovertyMeasures,
    gain_lose :: NamedTuple,
    income_hists1 :: NamedTuple,
    income_hists2 :: NamedTuple,
    metrs1 :: Union{Nothing,NamedTuple},
    metrs2 :: Union{Nothing,NamedTuple},
    child_poverty1 :: GroupPoverty,
    child_poverty2 :: GroupPoverty )::NamedTuple
    r1 = income_summary1[1,:]
    r2 = income_summary2[1,:]
    net1 = r1.net_inc_indirect
    net2 = r2.net_inc_indirect
    ben1 = r1.total_benefits
    ben2 = r2.total_benefits
    tax1 = r1.income_tax+r1.national_insurance+r1.employers_ni
    tax2 = r2.income_tax+r2.national_insurance+r2.employers_ni
    palma1 = inequality1.palma
    palma2 = inequality2.palma
    gini1 = inequality1.gini
    gini2 = inequality2.gini
    pov_headcount1 = poverty1.foster_greer_thorbecke[1]
    pov_headcount2 = poverty2.foster_greer_thorbecke[1]
    median_income1 = income_hists1.median
    median_income2 = income_hists2.median
    mean_income1 = income_hists1.mean
    mean_income2 = income_hists2.mean
    median_metr1,
    median_metr2,
    mean_metr1,
    mean_metr2 = if isnothing( metrs1 )
        -1,-1,-1,-1
    else 
        metrs1.median,
        metrs2.median,
        metrs1.mean,
        metrs2.mean
    end
    Δtax = tax2 - tax1
    Δben = ben2 - ben1

    return (; 
        gainers = gain_lose.gainers,
        losers = gain_lose.losers,
        no_change = gain_lose.nc,
        median_metr1,
        median_metr2,
        Δmedian_metr = median_metr2 - median_metr1,
        mean_metr1,
        mean_metr2,
        Δmean_metr = mean_metr2 - mean_metr1,
        median_income1,
        median_income2,
        Δmedian_income = median_income2 - median_income1,
        mean_income1,
        mean_income2,
        Δmean_income = mean_income2 - mean_income1,        
        ben1,
        ben2,
        tax1, 
        tax2,
        palma1,
        palma2,
        gini1,
        gini2,
        pov_headcount1,
        pov_headcount2,
        Δtax,
        Δben,
        net1,
        net2,
        net_cost = net1 - net2, # note 1-2 here
        net_direct = Δtax - Δben, 
        Δpalma = palma2 - palma1,
        Δgini = gini2 - gini1,
        Δpov_headcount = pov_headcount2 - pov_headcount1,
        child_poverty1 = child_poverty1.prop,
        child_poverty2 = child_poverty2.prop,
        Δchild_poverty = child_poverty2.prop - child_poverty1.prop )
end

function decs_to_df( onedec :: Matrix )::DataFrame
    d = DataFrame( onedec, ["Cumulative Population","Cumulative Income","Income Break","Average Income"] )
    metadata!(d, "caption", "Cumulative Income/Populations Shares, Income Breaks and Averages")
    colmetadata!(d, 1,"label", "% Population",)
    colmetadata!(d, 2,"label", "% Income",)
    colmetadata!(d, 3,"label", "Income Break; £s pw",)
    colmetadata!(d, 4,"label", "Average Income; £s pw",)
    return d
end


function povtrans_matrix_to_df( pmat :: Matrix )::DataFrame
    d = DataFrame( pmat, POVERTY_LABELS )
    insertcols!(d,1,:""=> POVERTY_LABELS )
    metadata!(d, "caption", "Movements in and out of poverty (counts of individuals) (Before in cols, after in rows).")
    return d
end

function mrs_matrix_to_df( pmat :: Matrix )::DataFrame
    d = DataFrame( pmat, POVERTY_LABELS )
    insertcols!(d,1,:""=> POVERTY_LABELS )
    metadata!(d, "caption", "Movements in and out of poverty (counts of individuals) (Before in cols, after in rows).")
    return d
end

# ---------------------------------------------------------------------------
# Affordability summaries.
#
# Ratios (cost as a % of income) have huge outliers where income is a few
# pence, so they're summarised as shares of households in bands and over
# thresholds, plus medians, never means. NaN in the hh frame means
# "undefined" (zero or negative income) and is counted separately.
# ---------------------------------------------------------------------------

const AFFORD_RATIO_COLS = [
    :aff_gross_rent_cost_income_ratio,
    :aff_net_rent_cost_income_ratio,
    :aff_gross_housing_costs_cost_income_ratio,
    :aff_net_housing_costs_cost_income_ratio ]

const AFFORD_RESIDUAL_COLS = [
    :aff_gross_housing_costs_residual_income_level,
    :aff_gross_housing_costs_mis_residual_level ]

# % of income; bands are [lower,upper)
const AFFORD_RATIO_BREAKS = [0.0, 10, 20, 30, 40, 50, 75, 100, Inf]
const AFFORD_RATIO_LABELS = [
    "Under 10%", "10-20%", "20-30%", "30-40%", "40-50%", "50-75%", "75-100%", "100% or more" ]
# "commonly used" thresholds: 30% (the usual housing affordability rule) and 50%
const AFFORD_RATIO_THRESHOLDS = [30.0, 50.0, 100.0]

# £pw residual income after the cost, relative to the (AHC) poverty line or the MIS; -ive = below it
const AFFORD_RESIDUAL_BREAKS = [-Inf, -200, -100, -50, 0, 50, 100, 200, 500, Inf]
const AFFORD_RESIDUAL_LABELS = [
    "Below -£200", "-£200 to -£100", "-£100 to -£50", "-£50 to £0",
    "£0 to £50", "£50 to £100", "£100 to £200", "£200 to £500", "£500 or more" ]

export AFFORD_RATIO_COLS, AFFORD_RESIDUAL_COLS, affordability_bands, affordability_summary

"Which band `v` falls in, `nothing` if NaN/missing"
function _afford_band( v, breaks )
    (ismissing(v) || isnan(v)) && return nothing
    return searchsortedlast( breaks, v ) |> i->clamp( i, 1, length(breaks)-1 )
end

"group values as column/row names: 'All' first, then each value of `by` in order"
function _afford_groups( hh :: AbstractDataFrame, by )
    groups = Pair{String,BitVector}[ "All" => trues( nrow( hh )) ]
    if ! isnothing( by )
        by in propertynames( hh ) || error( "affordability: no column `$by` to group by" )
        for g in sort( unique( hh[!,by] ))
            push!( groups, string(g) => hh[!,by] .== g )
        end
    end
    return groups
end

"""
Histogram-like table for one affordability column: one row per band, one
column per group ("All", then e.g. each tenure), values are % of the
(weighted) households in that group.

For ratio columns there are two extra rows before the bands:
"No cost" (ratio of zero - e.g. owners with no rent - or below), and
"No income (undefined)" (NaN: zero or negative income). The rows add up to 100.
For residual columns, NaN is also shown as "Undefined".
"""
function affordability_bands(
    hh :: AbstractDataFrame,
    col :: Symbol;
    by = :tenure_group,
    weight = :weight ) :: DataFrame
    is_ratio = col in AFFORD_RATIO_COLS
    breaks, labels = is_ratio ?
        (AFFORD_RATIO_BREAKS, AFFORD_RATIO_LABELS) :
        (AFFORD_RESIDUAL_BREAKS, AFFORD_RESIDUAL_LABELS)
    rowlabels = is_ratio ?
        vcat( ["No cost", "No income (undefined)"], labels ) :
        vcat( ["Undefined"], labels )
    out = DataFrame( band = rowlabels )
    for (gname, rows) in _afford_groups( hh, by )
        v = hh[rows, col]
        w = hh[rows, weight]
        tot = sum( w )
        shares = zeros( length( rowlabels ))
        for (x,wt) in zip( v, w )
            b = _afford_band( x, breaks )
            r = if isnothing( b )
                is_ratio ? 2 : 1
            elseif is_ratio && x <= 0
                1
            else
                b + (is_ratio ? 2 : 1)
            end
            shares[r] += wt
        end
        out[!,gname] = tot > 0 ? 100 .* shares ./ tot : shares
    end
    metadata!( out, "caption", "$(col): % of households in each band, by $(by)." )
    return out
end

"""
One row per affordability column and group, with the headline numbers:

* `households`: weighted count in the group;
* for ratios: `pct_with_cost` (ratio > 0), `pct_no_income` (undefined),
  `median` (of households with a cost and a positive income), and
  `pct_over_30/50/100` (% of *all* households in the group above that % of income);
* for the residuals (poverty line and MIS): `median` (£pw), `pct_below_zero` (% left
  below the line after paying the cost), `pct_below_minus_100`, and that `pct_below_zero`
  split into `pct_cost_induced` (above the line before the cost) and `pct_low_income`
  (below it even with no cost); see `Affordability.affordability_status`.

`by` is the household frame column to group by: `:tenure_group` (private renters, social
renters, owners, other; the default), `:tenure` (the detailed tenure types), any other
column, or `nothing` for "All" only. `weight` is the weight column: `:weight` (households)
or `:weighted_people` (people).

Not means: the ratios have enormous outliers where income is a few pence.
"""
function affordability_summary(
    hh :: AbstractDataFrame;
    by = :tenure_group,
    weight = :weight ) :: NamedTuple
    ratios = DataFrame(
        measure = Symbol[], group = String[], households = Float64[],
        pct_with_cost = Float64[], pct_no_income = Float64[], median = Float64[],
        pct_over_30 = Float64[], pct_over_50 = Float64[], pct_over_100 = Float64[] )
    residuals = DataFrame(
        measure = Symbol[], group = String[], households = Float64[],
        median = Float64[], pct_below_zero = Float64[], pct_below_minus_100 = Float64[],
        pct_cost_induced = Float64[], pct_low_income = Float64[] )
    pct( mask, w, tot ) = tot > 0 ? 100*sum( w[mask] )/tot : 0.0
    wmedian( v, w ) = isempty( v ) ? NaN : median( v, Weights( w ))
    # residual measures not calculated in this run (no poverty line, MIS switched off) are skipped
    rescols = [col for col in AFFORD_RESIDUAL_COLS
        if col in propertynames( hh ) && any( !isnan, hh[!,col] )]
    for (gname, rows) in _afford_groups( hh, by )
        w = hh[rows, weight]
        tot = sum( w )
        for col in AFFORD_RATIO_COLS
            col in propertynames( hh ) || continue
            v = hh[rows, col]
            defined = .! isnan.( v )
            withcost = defined .& (v .> 0)
            push!( ratios, ( col, gname, tot,
                pct( withcost, w, tot ),
                pct( .! defined, w, tot ),
                wmedian( v[withcost], w[withcost] ),
                [pct( defined .& (v .> t), w, tot ) for t in AFFORD_RATIO_THRESHOLDS]... ))
        end
        for col in rescols
            v = hh[rows, col]
            defined = .! isnan.( v )
            st = hh[rows, Symbol( col, "_status" )]
            push!( residuals, ( col, gname, tot,
                wmedian( v[defined], w[defined] ),
                pct( defined .& (v .< 0), w, tot ),
                pct( defined .& (v .< -100), w, tot ),
                pct( st .== afford_cost_induced, w, tot ),
                pct( st .== afford_low_income, w, tot )))
        end
    end
    bands = Dict( col => affordability_bands( hh, col; by, weight )
        for col in vcat( filter( in( propertynames( hh )), AFFORD_RATIO_COLS ), rescols ))
    return (; ratios, residuals, bands )
end

"""
Make the main summary tables from a set of results dataframes.
"""
function summarise_frames!( 
    frames :: NamedTuple,
    settings :: Settings;
    do_gain_lose :: Bool = true ) :: NamedTuple
    ns = size( frames.indiv )[1] # num systems
    income_summary = []
    gain_lose = []
    poverty = []
    inequality = []
    deciles = []
    quantiles = []
    metrs = []
    poverty_lines = []
    child_poverty = [] 
    income_hists = []
    taxable_income_hists = []
    povtrans_matrix = []
    povtrans_matrix_df = []
    headline_figures = []
    quantiles_df = []
    deciles_df = []
    affordability = []
    income_measure = income_measure_as_sym( settings.ineq_income_measure )
    # hhs with +ive incomes in every run - needed for some
    # inequality and poverty measures with logs in them
    # see the transcript in PovertyAndInequalityMeasures for why this works
    all_positives = positive_in_all( [f[!,income_measure] for f in frames.hh]... )

    poverty_line = get_default_poverty_line( settings )
    if isnothing( poverty_line )
        poverty_line = make_poverty_line( frames.hh[1], settings )
    end

    median_income_1 = median( frames.indiv[1][!,income_measure], Weights(frames.indiv[1].weight))

    for sysno in 1:ns
        # poverty relative to current system median
        if settings.poverty_line_source == pl_current_sys
            poverty_line = make_poverty_line( frames.hh[sysno], settings )
        end
        pos_incomes_df = @view frames.hh[sysno][all_positives,:]
        frames.indiv[sysno].metr_band = get_metr_band.( frames.indiv[sysno][!,:metr] )
        frames.indiv[sysno].short_metr_band = sh_get_metr_band.( frames.indiv[sysno][!,:metr] )
        frames.indiv[sysno].poverty_state = get_poverty_state.( frames.indiv[sysno][!,income_measure], median_income_1 )

        if settings.do_marginal_rates
            @show sysno names(frames.indiv[sysno])
            push!( metrs, metrs_to_hist( frames.indiv[1], frames.indiv[sysno] ))
            println( "metrs to hist done")
        end
        push!( income_hists, incomes_to_hist(
            frames.hh[sysno], 
            income_measure=income_measure ))
        push!( taxable_income_hists, make_taxable_income_hists(frames.income[sysno] ))
        push!( affordability, affordability_summary( frames.hh[sysno]; by = settings.affordability_by ))

        push!(income_summary, 
            summarise_inc_frame(frames.income[sysno]))
        println( "income summary")
        onedec = PovertyAndInequalityMeasures.binify( 
                frames.hh[sysno], 
                10; 
                weightcol=:weighted_people, 
                incomecol=income_measure )
        onedecdf = decs_to_df(onedec)

        push!( deciles, 
            onedec )
        push!( deciles_df, 
            onedecdf )
        
        println( "deciles")
        onequant = PovertyAndInequalityMeasures.binify( 
                frames.hh[sysno], 
                50; 
                weightcol=:weighted_people, 
                incomecol=income_measure  )
        push!( quantiles, onequant )
        onequantdf = decs_to_df(onequant) 
        push!( quantiles_df, onequantdf )
        println( "quantiles")
            
        all_inequality = make_inequality(
            frames.hh[sysno];
            weightcol=:weighted_people, 
            incomecol=income_measure  )
        positives_inequality = make_inequality_positive(
            pos_incomes_df;
            weightcol=:weighted_people, 
            incomecol=income_measure  )
        people_excluded_from_positives = all_inequality.population - positives_inequality.population
        household_count_excluded_from_positives = sum( .! all_positives )
            
        push!( inequality, 
            (; people_excluded_from_positives,
               household_count_excluded_from_positives,
               all_inequality, 
               positives_inequality ))
        println( "inequality")
        all_poverty = make_poverty(
            frames.hh[sysno],
            poverty_line;
            weightcol=:weighted_people, 
            incomecol=income_measure  )
        positives_poverty = make_poverty_positive(
            pos_incomes_df,
            poverty_line;
            weightcol=:weighted_people, 
            incomecol=income_measure  )
        time_to_ex :: Union{Real,Nothing} = if settings.growth > 0 
            time_to_exit( positives_poverty.watts, settings.growth)
        else
            nothing
        end
        push!(  
            poverty, (; 
                people_excluded_from_positives,
                household_count_excluded_from_positives,
                all_poverty, 
                positives_poverty,
                time_to_exit=time_to_ex ))
        println( "poverty")
        push!( poverty_lines, poverty_line )
        cp = calc_child_poverty( 
            poverty_line, 
            frames.hh[sysno],
            measure=income_measure
        )
        println( "child poverty")
        push!( child_poverty, cp )
        povtrans = make_povtrans_matrix(
            frames.indiv[1], 
            frames.indiv[sysno], 
            settings
        )
        povtrans_df = povtrans_matrix_to_df( povtrans )
        push!( povtrans_matrix, povtrans )
        push!( povtrans_matrix_df, povtrans_df )
    end   
    fill_in_deciles_and_poverty!(
        frames, 
        settings, 
        poverty_lines,
        deciles )
    println( "fill in deciles and poverty")
    if do_gain_lose
        for sysno in 1:ns 
            push!( gain_lose,
                make_gain_lose( 
                    posthh=frames.hh[sysno],
                    prehh=frames.hh[1], # FIXME add setting for comparison system
                    incomes_col=income_measure ))
        end
        println( "gain lose")
    end    
    if settings.do_legal_aid
        # note we're now always reseting these propensities
        # since some base assumptions might change e.g. capital modelling.
        # FIXME this is not thread-safe
        LegalAidOutput.create_propensities( frames.legalaid; reset_results = true  )
        LegalAidOutput.summarise_la_output!( settings, frames.legalaid )
    end
    short_income_summary = make_short_cost_summary( income_summary )
    very_short_income_summary = make_very_short_cost_summary( 
        short_income_summary, 
        # TODO frames.behavioural_results,
        V_SHORT_COST_ITEMS, 
        V_SHORT_COST_LABELS )
    for sysno in 1:ns
        # check for uncomputed METRs 
        metrs1, metrs2 = if settings.do_marginal_rates
            metrs[1],
            metrs[sysno]
        else
            nothing, nothing
        end
        push!( headline_figures, make_headline_figures(
            income_summary[1],
            income_summary[sysno],
            inequality[1].all_inequality,
            inequality[sysno].all_inequality,
            poverty[1].all_poverty,
            poverty[sysno].all_poverty,
            gain_lose[sysno],
            income_hists[1],
            income_hists[sysno],
            metrs1,
            metrs2,
            child_poverty[1],
            child_poverty[sysno]))
    end
    income_hists_df = income_hists_to_df( income_hists )
    metrs_df = if settings.do_marginal_rates
        metrs_to_df( metrs )
    else
       DataFrame()
    end
    return ( ;
        headline_figures,
        quantiles, 
        quantiles_df, 
        deciles, 
        deciles_df,
        income_summary, 
        poverty, 
        inequality, 
        metrs, 
        metrs_df,
        child_poverty,
        gain_lose,
        poverty_lines,
        short_income_summary,
        very_short_income_summary,
        income_hists,
        income_hists_df,
        taxable_income_hists,
        povtrans_matrix,
        povtrans_matrix_df,
        affordability,
        legalaid = frames.legalaid ) # FIXME remove LegalAid hard-wired here
end

function fm(v, r,c) 
    return if c == 1
        v
    elseif c < 7
        Format.format(v, precision=0, commas=true)
    else
        Format.format(v, precision=2, commas=true)
    end
    s
end

"""

"""
function format_gainlose(io::IOStream, title::String, gl::DataFrame)
    gl[!,1] = pretty.(gl[!,1])
    pretty_table(io, gl[!,1:end-1]; 
        backend = Val(:markdown),
        formatters=fm,alignment=[:l,fill(:r,6)...],
        title = title,
        header=["",
            "Lose £10.01+",
            "Lose £1.01-£10",
            "No Change",
            "Gain £1.01-£10",
            "Gain £10.01+",
            "Av. Change"])
end

"""
Write everything from the summaries into a directory
constructed from the settings output filename and the run name.
Writes CSV for the income summaries and quantiles and markdown for the rest.
"""
function dump_summaries( outdir :: AbstractString, settings :: Settings, summary :: NamedTuple )
    ns = length( summary.income_summary ) # num systems
    open(joinpath( outdir, "index.md"), "w") do lio
        println( lio, DUMP_FILE_DESCRIPTION )
    end
    fname = joinpath( outdir, "short_income_summary.csv")
    CSV.write( fname, summary.short_income_summary;delim=',' )

    fname = joinpath( outdir, "incomes-histogram-df.csv")
    CSV.write( fname, summary.income_hists_df )

    fname = joinpath( outdir, "poverty-inequality-metrs-child-poverty.md")
    io = open( fname, "w")    
    for fno in 1:ns
        fname = joinpath( outdir, "quantiles_$(fno).csv")
        CSV.write(fname, DataFrame(summary.quantiles[fno],
            [:population_share,:income_share,:income_threshold,:average_income]);delim=',' )
        fname = joinpath( outdir, "income_summary_$(fno).csv")
        CSV.write(fname, summary.income_summary[fno];delim=',' )

        println(io, "## Inequality Sys#$(fno)")
        println(io,to_md_table(summary.inequality[fno]))
        println(io, "## Poverty Sys#$(fno)")
        println(io,to_md_table(summary.poverty[fno]))
        println(io, "## Child Poverty Sys#$(fno)")
        println(io, to_md_table(summary.child_poverty[fno]))
        println(io, "## Poverty Line#$(fno)")
        println(io, summary.poverty_lines[fno])

        if fno > 1
            CSV.write( joinpath( outdir, "gain-lose-by-tenure-$(fno)-vs-1.csv"), summary.gain_lose[fno].ten_gl)
            CSV.write( joinpath( outdir, "gain-lose-by-deciles-$(fno)-vs-1.csv"), summary.gain_lose[fno].dec_gl)
            CSV.write( joinpath( outdir, "gain-lose-by-num-children-$(fno)-vs-1.csv"), summary.gain_lose[fno].children_gl)
            CSV.write( joinpath( outdir, "gain-lose-by-household Type-$(fno)-vs-1.csv"), summary.gain_lose[fno].hhtype_gl)
            CSV.write( joinpath( outdir, "gain-lose-by-region-$(fno)-vs-1.csv"), summary.gain_lose[fno].reg_gl)
            CSV.write( joinpath( outdir, "gain-lose-by-tenure-examples-$(fno)-vs-1.csv"), summary.gain_lose[fno].ten_examples)
            CSV.write( joinpath( outdir, "gain-lose-by-deciles-examples-$(fno)-vs-1.csv"), summary.gain_lose[fno].dec_examples)
            CSV.write( joinpath( outdir, "gain-lose-by-num-children-examples-$(fno)-vs-1.csv"), summary.gain_lose[fno].children_examples)
            CSV.write( joinpath( outdir, "gain-lose-by-household Type-examples-$(fno)-vs-1.csv"), summary.gain_lose[fno].hhtype_examples)
            CSV.write( joinpath( outdir, "gain-lose-by-region-examples-$(fno)-vs-1.csv"), summary.gain_lose[fno].reg_examples)
            CSV.write( joinpath( outdir, "poverty-transition-matrix-$(fno)-vs-1.csv"), summary.povtrans_matrix_df[fno])
        end
        
        CSV.write( joinpath( outdir, "deciles-$(fno).csv"), summary.deciles_df[fno])
        if haskey( summary, :affordability )
            aff = summary.affordability[fno]
            CSV.write( joinpath( outdir, "affordability-ratios-summary-$(fno).csv"), aff.ratios )
            CSV.write( joinpath( outdir, "affordability-residuals-summary-$(fno).csv"), aff.residuals )
            for (col, bands) in aff.bands
                CSV.write( joinpath( outdir, "affordability-bands-$(col)-$(fno).csv"), bands )
            end
        end
        write_hist(joinpath( outdir, "incomes-histogram-$(fno).csv"), summary.income_hists[fno] )
        for measure in TAXABLE_INCOME_MEASURES
            write_hist(joinpath( outdir, "taxable-incomes-histogram-$(measure)-$(fno).csv"),summary.taxable_income_hists[fno][measure] )
        end
        if settings.do_marginal_rates
            write_hist(joinpath( outdir, "metrs-histogram-$(fno).csv"), summary.metrs[fno] )
            CSV.write(  joinpath( outdir, "metrs-transition-matrix-df-$(fno).csv" ), summary.metrs[fno].transmat_df )
        end

    end
    close(io)
    if settings.do_legal_aid
        LegalAidOutput.dump_tables( summary.legalaid, settings; num_systems=nc )            
    end
    if settings.do_marginal_rates
        CSV.write( joinpath( outdir, "metrs-histogram-df.csv"), summary.metrs_df )
    end
end

function dump_summaries( settings :: Settings, summary :: NamedTuple )
    outdir = joinpath( settings.output_dir, basiccensor( settings.run_name ))
    mkpath( outdir )
    dump_summaries( outdir, settings, summary )
end

"""
Restore the main output frames saved with `dump_frames`.
"""
function restore_frames( dir :: AbstractString, num_systems :: Integer )::NamedTuple
    frames = (;
        hh = DataFrame[],
        bu = DataFrame[],
        indiv = DataFrame[],
        income = DataFrame[],
        behavioural_results = DataFrame[],
        legalaid = [])
    for fno in 1:num_systems
        fname = joinpath( dir, "hh_$(fno).csv")
        hf = CSV.File( fname, delim=',') |> DataFrame
        hf.hid = BigInt.(hf.hid ) # force indexes to be bigints
        push!(frames.hh, hf )
        fname = joinpath( dir, "bu_$(fno).csv")
        bf = CSV.File( fname; delim=',') |> DataFrame
        push!( frames.bu, bf )
        fname = joinpath( dir, "indiv_$(fno).csv")
        idf = CSV.File( fname; delim=',') |> DataFrame
        idf.hid = BigInt.(idf.hid)
        idf.pid = BigInt.(idf.pid)
        push!( frames.indiv, idf )
        fname = joinpath( dir, "income_$(fno).csv")
        iif = CSV.File( fname; delim=',') |> DataFrame
        iif.hid = BigInt.(iif.hid)
        iif.pid = BigInt.(iif.pid)
        push!( frames.income, iif )
        fname = joinpath( dir, "sfc-behavioural_adjustments-$(fno)-vs-1.csv")
        push!(frames.behavioural_results, CSV.File( fname; delim=',') |> DataFrame )
        # empty reference here
        push!(frames.legalaid, nothing ) # just needed for summaries
    end
    return frames;
end

"""
Write the main disaggregated dataframes to files in `outdir` in CSV format.
Files currently are:

* hh_<fno>.csv
* bu_<fno>.csv (not really used)
* indiv<fno>.csv
* income<fno>.csv
* "sfc-behavioural_adjustments-<fno>-vs-1.csv

where `fno` is 1 ... num systems

"""
function dump_frames(
    outdir :: AbstractString,
    frames :: NamedTuple;
    append :: Bool = false )
    ns = size( frames.indiv )[1] # num systems
    for fno in 1:ns
        fname = joinpath( outdir, "hh_$(fno).csv")
        CSV.write( fname, frames.hh[fno]; append=append,delim=',')
        fname = joinpath( outdir, "bu_$(fno).csv")
        CSV.write( fname, frames.bu[fno]; append=append, delim=',')
        fname = joinpath( outdir, "indiv_$(fno).csv")
        CSV.write( fname, frames.indiv[fno];append=append, delim=',')
        fname = joinpath( outdir, "income_$(fno).csv")
        CSV.write( fname, frames.income[fno]; delim=',')
        CSV.write( joinpath( outdir, "sfc-behavioural_adjustments-$(fno)-vs-1.csv"), frames.behavioural_results[fno] )        
    end
end

"""
Dump the raw output dataframes to a directory made from settings.output dir and the run name.
"""
function dump_frames(
    settings :: Settings,
    frames :: NamedTuple;
    append :: Bool = false )
    outdir = joinpath( settings.output_dir, basiccensor( settings.run_name ))
    mkpath( outdir )
    dump_frames( outdir, frames; append=append )
end

end # Module STBOutput
