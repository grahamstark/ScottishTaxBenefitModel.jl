module IncomeTaxCalculations

#
# This module calculates income tax for an individual (and also, at the end a married couple).
# It's based mainly on the descriptions and examples in the excellent Melville's Taxation:
# Melville, Alan. 2019. Melville’s Taxation: Finance Act 2019. 25th ed. London. (and 2020 edition).
#
# TODO 10/12/2025 This passes all its tests but desperately needs a refactor
# - use the savings function for all 4 income types
# - use the SavingsResult record from Results for disagg output
# - refactor the reducer bit into a function.
# 
using Dates
using Dates: Date, now, TimeType, Year
using Parameters: @with_kw

using ScottishTaxBenefitModel

using .Definitions

using .ModelHousehold: 
    Person

using .STBParameters: 
    IncomeTaxSys,
    AgeLimits,
    reached_state_pension_age

using .GeneralTaxComponents: 
    RateBands, 
    TaxResult, 
    calctaxdue, 
    delete_thresholds_up_to
    # , *

using .Utils: 
    get_if_set

using .Incomes

using .Results: 
    BenefitUnitResult,
    IndividualResult, 
    ITResult,
    SavingsResult

export 
    apply_allowance,
    calc_income_tax!, 
    calculate_company_car_charge,
    old_enough_for_mca

## FIXME just use the dict..
function guess_car_percentage_2020_21( sys :: IncomeTaxSys, company_car_fuel_type :: Fuel_Type )
    return sys.company_car_charge_by_CO2_emissions[company_car_fuel_type]
end

function calculate_company_car_charge(
    pers   :: Person,
    sys    :: IncomeTaxSys,
    calculator :: Function = guess_car_percentage_2020_21 ) :: Real
    value = max(0.0, pers.company_car_value-
        pers.company_car_contribution )
    if pers.fuel_supplied > 0.0
        value += sys.fuel_imputation
    end
    prop = calculator( sys, pers.company_car_fuel_type )
    value * prop
end

"""
Very rough approximation to MCA age - ignores all months since we don't have that in a typical dataset
TODO maybe overload this with age as a Date?
"""
function old_enough_for_mca(
    sys            :: IncomeTaxSys,
    age            :: Integer,
    model_run_date :: TimeType = now() ) :: Bool
    (model_run_date - Year(age)) < sys.mca_date
end

function calculate_allowance( 
    pers::Person, 
    sys :: IncomeTaxSys )::Real
    allowance = sys.personal_allowance
    if pers.registered_blind
        allowance += sys.blind_persons_allowance
    end   
    allowance
end

function apply_allowance( allowance::Real, income::Real )::Tuple
    r = max( 0.0, income - allowance )
    allowance = max(0.0, allowance-income)
    allowance,r
end


"""
  from Melville, ch13.(14 in 2023- editions)
  Changes are in itres: add to pension fields and extend bands
  notes:
  Melville talks of "earned income" - using non-savings income
  FIXME: check: does the personal_allowance_income_limit get bumped up?
"""
function calculate_pension_taxation!(
    pres   :: IndividualResult,
    sys    :: IncomeTaxSys,
    total_income::Real )

    pres.it.property_thresholds = copy( sys.property_thresholds )
    pres.it.savings_thresholds = copy( sys.savings_thresholds )
    pres.it.dividend_thresholds = copy( sys.dividend_thresholds )
    pres.it.non_savings_thresholds = copy( sys.non_savings_thresholds )
    # fixme check avs here
    # FIXME not right?
    avc = pres.income[avcs]
    pen = pres.income[employee_pension_contributions] +
        pres.income[employer_pension_contributions]
    eligible_contribs = avc + pen
    if eligible_contribs <= 0.0
        return
    end
    max_relief = sys.pension_contrib_annual_allowance
    if total_income < sys.pension_contrib_basic_amount
        max_relief = sys.pension_contrib_basic_amount
    end
    if total_income > sys.pension_contrib_threshold_income
        excess = total_income - sys.pension_contrib_threshold_income
        max_relief = max( sys.pension_contrib_annual_minimum,
            sys.pension_contrib_annual_allowance - excess*sys.pension_contrib_withdrawal_rate )
    end
    # # println( "total_income $total_income max_relief $max_relief eligible_contribs $eligible_contribs" )
    # FIXME replace with basic rate!
    # addto_thresh = sys.non_savings_rates[1] == 0 ? 2 : 1
    eligible_contribs = min( eligible_contribs, max_relief );
    pres.it.pension_eligible_for_relief = eligible_contribs
    basic_rate = sys.non_savings_rates[ sys.non_savings_basic_rate ]
    # # println("total_income=$total_income max_relief=$max_relief eligible_contribs=$eligible_contribs basic_rate=$basic_rate sys.pension_contrib_withdrawal_rate=$(sys.pension_contrib_withdrawal_rate)")
    gross_contribs = eligible_contribs/(1-basic_rate)
    pres.it.pension_relief_at_source = gross_contribs - eligible_contribs
    pres.it.non_savings_thresholds[sys.non_savings_basic_rate:end] .+= gross_contribs
    pres.it.property_thresholds[sys.non_savings_basic_rate:end] .+= gross_contribs
    pres.it.savings_thresholds .+= gross_contribs
    pres.it.dividend_thresholds .+= gross_contribs
end

function do_one_savings_tax(
    ;
    basic_rate :: Integer,
    rates::RateBands,
    thresholds::RateBands,
    personal_allowance :: T,
    savings_allowance::T,
    savings_income::T,
    taxable_income::T,
    previous_taxable::T )::SavingsResult{T} where T <: AbstractFloat
    if length(rates) == 0
        res = SavingsResult{T}()
        res.remaining_personal_allowance = personal_allowance
        return res
    end
    base_thresholds=deepcopy(thresholds)
    base_rates=deepcopy(rates)
    bn = length( base_rates )
    # @show "Before delete_thresholds_up_to" rates thresholds previous_taxable savings_income personal_allowance savings_allowance
    savings_rates, savings_thresholds = delete_thresholds_up_to(
        rates=base_rates,
        thresholds=base_thresholds,
        upto=previous_taxable )
    num_deleted = bn - length( savings_rates )
    basic_rate = min( basic_rate, length(savings_rates))
    # @show "After delete_thresholds_up_to" savings_rates savings_thresholds
    psa = 0.0
    if savings_allowance > 0
        psa = savings_allowance
        if(basic_rate > 0) # any thresholds?
            if (taxable_income > base_thresholds[end])
                psa = 0.0
            elseif taxable_income > base_thresholds[basic_rate] # above the basic rate FIXME parameterise '2' here
                psa *= 0.5 # FIXME parameterise 0.5 here
            end
        end
        if psa > 0.0 ## if we haven't deleted the zero band already, just widen it
            if savings_rates[1] == 0.0
                savings_thresholds[1] += psa;
            else ## otherwise, insert a  new one.
                savings_thresholds = vcat([psa], savings_thresholds )
                savings_rates = vcat([0.0], savings_rates )
            end
        end
    end # we have a personal_savings_allowance
    personal_allowance,taxable = apply_allowance( personal_allowance, savings_income )
    # @show "afterapply_allowance" personal_allowance taxable
    tax = calctaxdue(
        taxable=taxable,
        rates=savings_rates,
        thresholds=savings_thresholds )
    is_above_basic_rate = (num_deleted + tax.end_band) > basic_rate
    return SavingsResult{T}(
        tax.due, 
        taxable,
        tax.end_band, 
        savings_rates, 
        savings_thresholds,
        personal_allowance,
        is_above_basic_rate,
        psa )
end


"""

Complete(??) income tax calculation, based on the Scottish/UK 2019 system.
Mostly taken from Melville (2019) chs 2-4.

FIXME this is too long and needs broken up.

problems:

1. we do this in strict non-savings, savings, dividends order; see 2(11) for examples where it's now advantageous to use a different order
2.


"""
function calc_income_tax!(
    pres   :: IndividualResult{T},
    pers   :: Person{T},
    sys    :: IncomeTaxSys{T},
    age_limits :: AgeLimits,
    spouse_transfer = zero(T) ) where T <: Real
    if sys.abolished
        return;
    end
    # println( "## calc_income_tax! \nentered for pid $pers.pid\n\n")
    total_income = isum( pres.income, sys.all_taxable )
    non_savings_income = isum( pres.income, sys.non_savings_income )
    savings_income = isum( pres.income, sys.savings_income )
    dividends_income = isum( pres.income, sys.dividend_income )
    property_income = isum( pres.income, sys.property_income )
    if property_income < 0 
        # FIXME - if there's a a property income tax, offset property losses 
        # against non_savings_income. NO IDEA if this would be right
        non_savings_income += property_income
        property_income = 0.0
    end
    allowance = calculate_allowance( pers, sys )
    adjusted_net_income = total_income
    # @show total_income non_savings_income savings_income dividends_income property_income 
    calculate_pension_taxation!( pres, sys, total_income )
    adjusted_net_income += calculate_company_car_charge(pers, sys)
    non_savings_tax = TaxResult(0.0, 0)
    savings_tax = SavingsResult{T}()
    property_tax = SavingsResult{T}()
    dividend_tax = TaxResult(0.0, 0)
    if adjusted_net_income > sys.personal_allowance_income_limit
        allowance =
            max(0.0,
                allowance -
                    sys.personal_allowance_withdrawal_rate*(
                        adjusted_net_income - sys.personal_allowance_income_limit ))
    end
    taxable_income = adjusted_net_income-allowance
    # note: we copy from the expanded versions from pension_contributions
     # FIXME model all this with parameters
    non_savings_taxable = 0.0
    #savings_taxable = 0.0
    dividends_taxable = 0.0
    pres.it.non_savings_rates = sys.non_savings_rates        
    if taxable_income > 0
        # @show "before: " allowance non_savings_income
        allowance,non_savings_taxable = apply_allowance( allowance, non_savings_income )
        # @show "allowance after initial apply allowance" allowance non_savings_taxable
        non_savings_tax = calctaxdue(
            taxable=non_savings_taxable,
            rates=sys.non_savings_rates,
            thresholds=pres.it.non_savings_thresholds )
        previous_taxable = non_savings_taxable
        pres.it.is_above_basic_rate = non_savings_tax.end_band > sys.non_savings_basic_rate
        
        # println( "\n ### savings tax entering: property income\n\n")
        property_tax = do_one_savings_tax(
            basic_rate = sys.property_basic_rate,
            rates = sys.property_rates,
            thresholds=pres.it.property_thresholds,
            personal_allowance = allowance,
            savings_allowance=sys.personal_property_allowance,
            taxable_income=taxable_income,
            savings_income=property_income,
            previous_taxable=previous_taxable )
         # # @show property_tax        
        previous_taxable += property_tax.taxable 
        pres.it.property_result = property_tax
        pres.it.property_rates = property_tax.rates
        pres.it.property_thresholds= property_tax.savings_thresholds
        pres.it.personal_property_allowance = property_tax.savings_allowance
        pres.it.is_above_basic_rate |= property_tax.is_above_basic_rate
        allowance = property_tax.remaining_personal_allowance
        # println( "allowance: after property tax $allowance")

        # println( "\n ### savings tax entering: savings income\n\n")
        savings_tax = do_one_savings_tax(
            basic_rate = sys.savings_basic_rate,
            rates = sys.savings_rates,
            thresholds=pres.it.savings_thresholds,
            personal_allowance = allowance,
            savings_allowance=sys.personal_savings_allowance,
            taxable_income=taxable_income,
            savings_income=savings_income,
            previous_taxable=previous_taxable)
         # # @show savings_tax
        # FIXME 
        pres.it.savings_result = savings_tax
        pres.it.savings_rates = savings_tax.rates
        pres.it.savings_thresholds= savings_tax.savings_thresholds
        pres.it.personal_savings_allowance = savings_tax.savings_allowance
        pres.it.is_above_basic_rate |= savings_tax.is_above_basic_rate
        allowance = savings_tax.remaining_personal_allowance
        # println( "allowance: after savings tax $allowance")
        previous_taxable += savings_tax.taxable 
        # FIXME use the function
        # Dividends
        # see around example 8-9 ch2
        allowance,dividends_taxable =
            apply_allowance( allowance, dividends_income )
        dividend_rates=deepcopy(sys.dividend_rates)
        dividend_thresholds=deepcopy(pres.it.dividend_thresholds )
        # always preserve any bottom zero rate
        add_back_zero_band = false
        zero_band = 0.0
        copy_start = 1
        # handle the zero rate
        if dividend_rates[1] == 0.0
            add_back_zero_band = true
            zero_band = dividend_thresholds[1]
            previous_taxable += min( zero_band, dividends_taxable )
            copy_start = 2
        end
        dividend_rates, dividend_thresholds =
            delete_thresholds_up_to(
                rates=dividend_rates[copy_start:end],
                thresholds=dividend_thresholds[copy_start:end],
                upto=previous_taxable );
        if add_back_zero_band
            dividend_rates = vcat( [0.0], dividend_rates )
            dividend_thresholds .+= zero_band # push all up
            dividend_thresholds = vcat( zero_band, dividend_thresholds )
        end
        pres.it.dividend_rates = dividend_rates
        pres.it.dividend_thresholds= dividend_thresholds
        # !!! FIXME pres.it.is_above_basic_rate |= property_tax.is_above_basic_rate
        
        # # println( "allowance: after dividend tax $allowance")
        
        dividend_tax = calctaxdue(
            taxable=dividends_taxable,
            rates=dividend_rates,
            thresholds=dividend_thresholds )
    else # some allowance left
        allowance = -taxable_income # e.g. allowance - taxable_income
    end
   
    #
    # tax reducers
    #
    @assert non_savings_tax.due >= 0
    @assert savings_tax.due >= 0
    @assert dividend_tax.due >= 0
    @assert property_tax.due >= 0
    total_tax = non_savings_tax.due+savings_tax.due+dividend_tax.due+property_tax.due
    nst = non_savings_tax.due
    st = savings_tax.due
    dt = dividend_tax.due
    pt = property_tax.due
     # # @show allowance spouse_transfer
    # FIXME refactor this 
    if spouse_transfer > 0
        # note that if scotland sets a high basic rate the sp_reduction here
        # can wipe out all savings taxes which should be remitted to uk gov 
        sp_reduction =
            sys.non_savings_rates[sys.non_savings_basic_rate]*spouse_transfer
        total_tax = max( 0.0, total_tax - sp_reduction )
        # assign spouse reduction to non-savings - needed for Scottish income tax
        nst -= sp_reduction
        # # println( "nst $nst sp_reduction=$sp_reduction total_tax=$total_tax")
        # spare to property tax
        if nst < 0.0
            # assign any leftover to savings tax
            pt += nst # subtract, really
            nst = 0.0
        end
        # spare to savings tax
        if pt < 0.0 
            st += pt # subtract, really
            pt = 0.0
        end
        # spare to dividend tax
        if st < 0.0
            # assign any leftover to savings tax
            dt = max(0.0, dt+st) # subtract, really
            st = 0.0
        end
    end
    pen_reduction = 0.0
    if reached_state_pension_age( age_limits, pers.age, pers.sex )
        # FIXME simplify
        brate = sys.non_savings_rates[sys.non_savings_basic_rate]
        pen_reduction = brate * sys.pensioner_allowance
        pexcess = total_income - (sys.pensioner_allowance + sys.personal_allowance)
        if pexcess > 0
            pen_reduction -= sys.pensioner_allowance_withdrawal_rate*pexcess
            pen_reduction = max(0.0, pen_reduction )
        end
        total_tax = max( 0.0, total_tax - pen_reduction )
        # assign pension reduction to non-savings - needed for Scottish income tax
        nst -= pen_reduction
        # FIXME dup of above
        if nst < 0.0
            # assign any leftover to savings tax
            pt += nst # subtract, really
            nst = 0.0
        end
        # spare to savings tax
        if pt < 0.0 
            st += pt # subtract, really
            pt = 0.0
        end
        # spare to dividend tax
        if st < 0.0
            # assign any leftover to savings tax
            dt = max(0.0, dt+st) # subtract, really
            st = 0.0
        end
    end
    # total_tax -= pres.it.pension_relief_at_source 
    pres.income[income_tax] = nst + st + dt + pt
    
    pres.it.pen_reduction = pen_reduction
    pres.it.taxable_income = taxable_income
    pres.it.allowance = allowance
    pres.it.total_income = total_income
    pres.it.adjusted_net_income = adjusted_net_income
    
    # memo items, but we need 1st for Scottish Income Tax
    # !!! fixme last 3 wrong possibly if you have a property tax
    pres.it.non_savings_tax = nst # non_savings_tax.due, less transferrable allowances
    pres.it.non_savings_income = non_savings_income
    pres.it.non_savings_band = non_savings_tax.end_band
    pres.it.non_savings_taxable = non_savings_taxable
    
    pres.it.savings_tax = st
    pres.it.savings_band = savings_tax.end_band
    pres.it.savings_income = savings_income
    pres.it.savings_taxable = savings_tax.taxable
    
    pres.it.dividends_tax = dt
    pres.it.dividend_band = dividend_tax.end_band
    pres.it.dividends_income = dividends_income
    pres.it.dividends_taxable = dividends_taxable

    pres.it.property_tax = pt # property_tax.due, less transferrable allowances
    pres.it.property_band = property_tax.end_band
    pres.it.property_income = property_income
    pres.it.property_taxable = property_tax.taxable
    
    pres.it.unused_allowance = allowance
    # println( "allowance: final (unused allowance) tax $allowance")

    # println( "Final IT Result for person $(pers.pid)")
     # # @show pres
end

function allowed_to_transfer_allowance(
    sys  :: IncomeTaxSys;
    from :: ITResult,
    to   :: ITResult ) :: Bool

    can_transfer :: Bool = true
    if ! (from.unused_allowance > 0.0 &&
        to.unused_allowance <= 0.0)
         # nothing to transfer - this is actually wrong since
         # you can opt to transfer some allowance even if you
         # can technically use it.
        can_transfer = false
    elseif to.is_above_basic_rate 
        #=
        to.savings_band > sys.savings_basic_rate ||
        to.non_savings_band > sys.non_savings_basic_rate ||
        to.dividend_band > sys.dividend_basic_rate ||
        to.property_band > sys.property_basic_rate
        =#
        can_transfer = false
    end
    ## TODO disallow if mca claimed
    return can_transfer
end # can_transfer


function calculate_mca( 
    pers :: Person, 
    tax :: ITResult, 
    sys :: IncomeTaxSys)::Real
    ## FIXME parameterise this
    mca = sys.married_couples_allowance
    if tax.adjusted_net_income > sys.mca_income_maximum
        mca = max( sys.mca_minimum, mca -
           (tax.adjusted_net_income-sys.mca_income_maximum)*sys.mca_withdrawal_rate)
    end
    mca * sys.mca_credit_rate
end

"""
 FIXME maybe send an actual benefit unit in here? With kids..
"""
function calc_income_tax!(
    bres   :: BenefitUnitResult,
    head   :: Person,
    spouse :: Union{Nothing, Person},
    sys    :: IncomeTaxSys,
    age_limits :: AgeLimits )
    # println( "## calc_income_tax! (main routine) head.\n")
    hdres = bres.pers[head.pid]
    calc_income_tax!( hdres, head, sys, age_limits )
    # FIXME the transferable stuff here
    # is not quite right as you can elect to transfer more than
    # the surplus allowance in some cases.
    # also - add in restrictions on transferring to
    # higher rate payers.
    if spouse !== nothing
        # println( "## calc_income_tax! Spouse calc.\n")
        spres = bres.pers[spouse.pid]
        calc_income_tax!( spres, spouse, sys, age_limits )
        # This is not quite right - you can't claim the
        # MCA AND transfer an allowance. We're assuming
        # always MCA first (I think it's always more valuable?)
        if old_enough_for_mca( sys, head.age ) || old_enough_for_mca( sys, spouse.age )
            # shoud usually just go to the head but.. some stuff about partner
            # with greater income if married after 2005 and you can elect to do this if
            # married before, so:
            if hdres.it.adjusted_net_income > spres.it.adjusted_net_income
                hdres.it.mca = calculate_mca( head, hdres.it, sys )
                hdres.income[income_tax] = max( 0.0, hdres.income[income_tax]- hdres.it.mca )
                # FIXME not quite right - trickle down to savings/divs
                if hdres.it.mca > 0
                    hdres.it.non_savings_tax = max( 0.0, hdres.it.non_savings_tax - hdres.it.mca )
                end
            else
                spres.it.mca = calculate_mca( spouse, spres.it, sys )
                spres.income[income_tax] = max( 0.0, spres.income[income_tax] - spres.it.mca )
                if spres.it.mca > 0
                    spres.it.non_savings_tax = max( 0.0, spres.it.non_savings_tax - spres.it.mca )
                end
            end
        end
        if spres.it.mca == 0.0 == hdres.it.mca
            if allowed_to_transfer_allowance( sys, from=spres.it, to=hdres.it )
                transferable_allow = min( spres.it.unused_allowance, sys.marriage_allowance )
                calc_income_tax!( hdres, head, sys, age_limits, transferable_allow )
                hdres.it.transferred_allowance = transferable_allow
            elseif allowed_to_transfer_allowance( sys, from=hdres.it, to=spres.it )
                transferable_allow = min( hdres.it.unused_allowance, sys.marriage_allowance )
                calc_income_tax!( spres, spouse, sys, age_limits, transferable_allow )
                spres.it.transferred_allowance = transferable_allow
            end
        end
        if spres.income[income_tax] < 0.0 
            # println( spouse.income )
            # println( spres.it )
            # println( spres.income )
            @assert false "income tax can't be negative; spouse; pid=$(spouse.pid)"
        end
        if spres.it.non_savings_tax > spres.income[income_tax]
            # println( spouse.income )
            # println( spres.it )
            # println( spres.income )
            @assert false "non savings part can't be greater than total income tax; spouse ; pid=$(spouse.pid)"
        end
    end
    if hdres.income[income_tax] < 0.0 
        # println( head.income )
        # println( hdres.it )
        # println( hdres.income )
    
        @assert false "income tax can't be negative; head; pid=$(head.pid)"
    end
    if hdres.it.non_savings_tax > hdres.income[income_tax]
        # println( head.income )
        # println( hdres.it )
        # println( hdres.income )
        @assert false "non savings part can't be greater than total income tax; head ; pid=($head.pid)"
    end
end # calc_income_tax

end # module
