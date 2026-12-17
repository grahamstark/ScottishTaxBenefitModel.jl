module Results
    #
    # This module models a complete set of calculation results for all the members of a single household (tax due, benefits entitled to, marginal rate, etc.)
    # It also contains code to map from the Dictionary to Array representation of incomes.
    #
    # FIXME this badly needs rewritten to mirror the structure of the Household in ModelHousehold.jl
    #
    using Parameters: @with_kw
    using DataFrames
    using StaticArrays

    using ScottishTaxBenefitModel
    
    using .Definitions
    
    using .GeneralTaxComponents: RateBands

    using .ModelHousehold: 
        BenefitUnit, 
        BenefitUnits, 
        Household, 
        Person, 
        Pid_Array,
        get_benefit_units

    using .Incomes
    using .RunSettings
    using .Utils:
        to_md_table,
        make_crosstab
    using .EquivalenceScales
    
    using .Affordability

    export
        BenefitCapResults,
        BenefitUnitResult,
        HouseholdResult,
        HousingResult,
        IndirectTaxResult,
        IndividualResult,
        ITResult,
        LegalAidResult,
        LMTCanApplyFor,
        LMTIncomes,
        LMTResults,
        LocalTaxes,
        NIResult, 
        OneLegalAidResult,
        SavingsResult,
        UCResults,
        WealthTaxResult,
        aggregate_tax,
        aggregate!,
        get_indiv_result,
        get_net_income,
        gross_pension_contributions,
        has_any,
        init_benefit_unit_result,
        init_household_result,
        map_incomes,
        to_string,
        total,
        tozero!

    const TWO_ADS_EQ_SCALES = get_equivalence_scales(Float64,[
           EQ_Person(30,eq_head),
           EQ_Person(30,eq_spouse_of_head) ] )

    @with_kw mutable struct BenefitCapResults{RT<:Real}
        cap :: RT = zero(RT)
        cap_benefits :: RT = zero(RT)
        reduction :: RT = zero(RT)
        not_applied = false
    end

    @with_kw mutable struct AdditionalScottishBenefits{RT<:Real}
        school_meals = zero(RT)
        best_start_foods = zero(RT)
        best_start_grant = zero(RT)
        child_winter_heating_payment = zero(RT)
        employment_injury_assistance  = zero(RT)
        funeral_support_payment = zero(RT)
        pension_age_winter_heating_payment  = zero(RT)
        scottish_welfare_fund = zero(RT)
        severe_disablement_allowance = zero(RT)
        winter_heating_payment = zero(RT)
        free_childcare = zero(RT)
    end

    function weekly_value( sb :: AdditionalScottishBenefits{RT} ) :: RT where RT <: Real
        wv = zero(RT)


        return wv
    end

    @with_kw mutable struct OneLegalAidResult{RT<:Real}
        net_income = zero(RT)
        gross_earnings = zero(RT)
        disposable_income = zero(RT)
        childcare = zero(RT)
        outgoings = zero(RT)
        housing = zero(RT)        
        work_expenses = zero(RT)
        repayments = zero(RT)
        maintenance = zero(RT)
        passported = false
        eligible   = false
        eligible_on_income = false
        eligible_on_capital = false
        income_contribution = zero(RT)
        income_contribution_pw = zero(RT)
        capital_contribution = zero(RT)
        income_allowances = zero(RT)
        capital = zero(RT)
        disposable_capital = zero(RT)
        capital_allowances = zero(RT)

        uc_income = zero(RT)
        uc_entitlement = zero(RT)
        extra_allowances = zero(RT)

        entitlement :: LegalAidStatus = la_none
    end

    @with_kw mutable struct LegalAidResult{RT<:Real}
        aa    = OneLegalAidResult{RT}()
        civil = OneLegalAidResult{RT}()
    end

    @with_kw mutable struct UCResults{RT<:Real}
        basic_conditions_satisfied :: Bool = false
        disqualified_on_capital :: Bool = false
        work_allowance :: RT = zero(RT)
        earnings_before_allowances :: RT = zero(RT)
        earned_income :: RT = zero(RT)
        untapered_earnings :: RT = zero(RT)
        other_income :: RT = zero(RT)
        tariff_income :: RT = zero(RT)
        standard_allowance  :: RT = zero(RT)
        child_element ::  RT = zero(RT)
        limited_capacity_for_work_activity_element ::  RT = zero(RT)
        carer_element ::  RT = zero(RT)
        childcare_costs :: RT = zero(RT)
        housing_element :: RT = zero(RT)
        other_housing_costs :: RT = zero(RT)
        assets :: RT = zero(RT)
        maximum  :: RT = zero(RT)
        total_income :: RT = zero(RT)
        transitional_protection :: RT = zero(RT)
        ctr :: RT = zero(RT)
        recipient :: BigInt = -1
    end
        
    @with_kw mutable struct LMTIncomes{RT<:Real}
        gross_earnings :: RT = zero(RT)
        net_earnings   :: RT = zero(RT)
        other_income   :: RT = zero(RT)
        total_income   :: RT = zero(RT)
        disregard :: RT = zero(RT)
        childcare :: RT = zero(RT)
        capital :: RT = zero(RT)
        tariff_income :: RT = zero(RT)
        disqualified_on_capital :: Bool = false
    end

    # 
    @with_kw mutable struct LMTCanApplyFor
        ctc  :: Bool = false
        esa :: Bool = false
        hb  :: Bool = false
        is :: Bool = false
        jsa :: Bool = false
        pc  :: Bool = false
        sc  :: Bool = false
        wtc  :: Bool = false
        ctr :: Bool = false
    end
        
    @with_kw mutable struct LMTResults{RT<:Real}
        #ctc :: RT = zero(RT) XX 
        #esa :: RT = zero(RT) x
        #hb  :: RT = zero(RT) x
        #is :: RT = zero(RT) x
        #jsa :: RT = zero(RT) x
        #pc  :: RT = zero(RT) x
        #sc   :: RT = zero(RT) x
        #wtc  :: RT = zero(RT)
        #ctr  :: RT = zero(RT) x
        
        ndds :: RT = zero(RT)
        mig  :: RT = zero(RT)
        mig_recipient :: BigInt = -1

        # total_benefits :: RT = zero(RT) #  hb and ctr
        
        # FIXME better name than MIG here
        # FIXME rename premia => premium everywhere here
        mig_premia :: RT = zero(RT)
        mig_allowances :: RT = zero(RT)
        mig_incomes = LMTIncomes{RT}()
        sc_incomes = LMTIncomes{RT}()
        
         
        ctc_elements :: RT = zero(RT)   
        wtc_income  :: RT = zero(RT)
        wtc_elements :: RT = zero(RT)
        wtc_ctc_threshold :: RT = zero(RT)
        wtc_ctc_tapered_excess :: RT = zero(RT)
        wtc_recipient :: BigInt = -1
        cost_of_childcare :: RT = zero(RT)

        hb_passported :: Bool = false

        # TODO FIXME
        other_housing_costs :: RT = zero(RT)

        hb_premia :: RT = zero(RT)
        hb_allowances :: RT = zero(RT)
        hb_incomes = LMTIncomes{RT}()
        hb_eligible_rent :: RT = zero(RT)
        hb_recipient :: BigInt = -1
        
        ctr :: RT = zero(RT)
        ctr_passported :: Bool = false
        ctr_premia :: RT = zero(RT)
        ctr_allowances :: RT = zero(RT)
        ctr_incomes = LMTIncomes{RT}()
        ctr_eligible_amount :: RT = zero(RT)
        ctr_recipient :: BigInt = -1

        pc_premia :: RT = zero(RT)
        pc_allowances :: RT = zero(RT)
        pc_incomes = LMTIncomes{RT}()
        pc_recipient :: BigInt = -1
        
        premia = LMTPremiaSet()
        can_apply_for = LMTCanApplyFor()
    end
    @with_kw mutable struct IndirectTaxResult{RT<:Real}
        VED :: RT = 0.0
        fuel_duty :: RT = 0.0
        VAT :: RT = 0.0
        excise_beer :: RT = 0.0
        excise_cider :: RT = 0.0
        excise_wine :: RT = 0.0
        excise_tobacco :: RT = 0.0
        # .. and so on
    end

    function total( it :: IndirectTaxResult{T}) :: T where T <:Real
        return it.VED + 
        it.fuel_duty + 
        it.VAT + 
        it.excise_beer + 
        it.excise_cider + 
        it.excise_wine + 
        it.excise_tobacco
    end

    @with_kw  mutable struct WealthTaxResult{RT<:Real}
        total_payable:: RT = zero(RT) 
        weekly_equiv :: RT = zero(RT)
    end
       
    @with_kw mutable struct NIResult{RT<:Real}
        above_lower_earnings_limit :: Bool = false
        # total_ni :: RT = 0.0
        class_1_primary    :: RT = 0.0
        class_1_primary_band :: Integer = 0
        class_1_secondary  :: RT = 0.0
        class_1_secondary_band :: Integer = 0
        class_2   :: RT = 0.0
        class_3   :: RT = 0.0
        class_4   :: RT = 0.0
        class_4_band :: Integer = 0
        assumed_gross_wage :: RT = 0.0
        class_1_primary_wage :: RT = 0.0
        class_4_se_income :: RT = 0.0
    end

    @with_kw mutable struct SavingsResult{RT<:Real}
        due=zero(RT)
        taxable=zero(RT)
        end_band=0
        rates=RT[] 
        savings_thresholds=RT[]
        remaining_personal_allowance=zero(RT)
        is_above_basic_rate = false
        savings_allowance=zero(RT)
    end


    @with_kw mutable struct ITResult{RT<:Real}
        # total_tax :: RT = 0.0
        taxable_income :: RT = 0.0
        adjusted_net_income :: RT = 0.0
        total_income :: RT = 0.0
        allowance   :: RT = 0.0
        
        non_savings_tax :: RT = 0.0
        non_savings_band :: Integer = 0
        non_savings_income :: RT = 0.0
        non_savings_taxable :: RT = 0.0
        
        savings_tax :: RT = 0.0
        savings_band :: Integer = 0
        savings_income :: RT = 0.0
        savings_taxable :: RT = 0.0
        
        property_tax :: RT = 0.0
        property_band :: Integer = 0
        property_income :: RT = 0.0
        property_taxable :: RT = 0.0
        
        dividends_tax :: RT = 0.0
        dividend_band :: Integer = 0
        dividends_income :: RT = 0.0
        dividends_taxable :: RT = 0.0
        
        unused_allowance :: RT = 0.0
        mca :: RT = 0.0
        transferred_allowance :: RT = 0.0
        pension_eligible_for_relief :: RT = 0.0
        pension_relief_at_source :: RT = 0.0

        is_above_basic_rate = false
        
        non_savings_thresholds :: RateBands = zeros(RT,0)
        savings_thresholds  :: RateBands = zeros(RT,0)
        dividend_thresholds :: RateBands = zeros(RT,0)
        property_thresholds :: RateBands = zeros(RT,0)
        
        non_savings_rates  :: RateBands = zeros(RT,0)
        savings_rates  :: RateBands = zeros(RT,0)
        dividend_rates :: RateBands = zeros(RT,0)
        property_rates :: RateBands = zeros(RT,0)

        savings_result = SavingsResult{RT}()
        property_result = SavingsResult{RT}()
        # FIXME these are currently unset
        non_savings_result = SavingsResult{RT}()
        dividends_result = SavingsResult{RT}()

        
        personal_savings_allowance :: RT = 0.0
        personal_property_allowance :: RT = 0.0
        pen_reduction :: RT = 0.0
    end
    
    @with_kw mutable struct IndividualResult{RT<:Real}
       net_income :: RT = zero(RT)
       ni = NIResult{RT}()
       it = ITResult{RT}()
       wealth = WealthTaxResult{RT}()
       metr = SKIPPED_CALCULATION
       replacement_rate :: RT = zero(RT)
       income = Incomes.make_a( RT );
    end

    function to_string( ir :: IndividualResult, depth=2 )::String
        s = to_md_table( ir, exclude=[:income], depth=depth )
        s *= #*repeat("#",depth)*"Incomes";
        s *= inctostr( ir.income )
        return s
    end
    
    @with_kw mutable struct BenefitUnitResult{RT<:Real} # FIXME make this a dynamic thing to match get_benefit_units
        income = Incomes.make_a( RT )
        net_income    :: RT = zero(RT)
        eq_net_income :: RT = zero(RT)
        legacy_mtbens = LMTResults{RT}()
        uc = UCResults{RT}()
        ctr = UCResults{RT}()
        bencap = BenefitCapResults{RT}()
        other_benefits  :: RT = zero(RT)
        pers = Dict{BigInt,IndividualResult{RT}}() # FIXME name change to `people` 
        adults = Pid_Array()
        route :: LegacyOrUC = legacy_bens
        legalaid = LegalAidResult{RT}()
    end

    function to_string( br :: BenefitUnitResult, depth=1 )::String
        s = to_md_table( br, exclude=[:pers,:adults,:income], depth=depth )
        s *= "#### Benefit Unit Incomes "
        s *= inctostr(br.income)
        for pid in sort(collect(keys(br.pers)))
            s *= "### Individual Result; Person $(pid)"
            s *= to_string( br.pers[pid] )
        end
        return s
    end

    function has_any( bur :: BenefitUnitResult, things... ) :: Bool
        for (pid,pers) in bur.pers
            if any_positive( pers.income, IncomeSet(things))
                return true
            end
        end
        return false
    end

    function has_any( bur :: BenefitUnitResult, things :: IncomeSet ) :: Bool
        for (pid,pers) in bur.pers
            if any_positive( pers.income, things)
                return true
            end
        end
        return false
    end

    @with_kw mutable struct LocalTaxes{RT<:Real}
        # council_tax :: RT = zero(RT) 
        # this isn't really used at present since local_taxes
        # are in the incomes list, but we'll keep it around for modelling other types of local 
        # tax in future.
        thing_just_to_make_with_kw_work :: RT = -99
    end

    # TODO 1/7/25 - replicate income definition here *carefully*
    # https://www.gov.uk/government/statistics/households-below-average-income-for-financial-years-ending-1995-to-2021/household-below-average-income-series-quality-and-methodology-information-report-fye-2021#income-definition

    function calc_net_income(incs::AbstractArray{T})::T where T
        n :: T = isum(incs, 
            ALL_INCOMES, # _EXCEPT_HOUSING_BENEFITS, 
            deducted=DIRECT_TAXES_AND_DEDUCTIONS )
        return n
    end


    @with_kw mutable struct HousingResult{RT<:Real}
        allowed_rooms :: Int = 0
        excess_rooms :: Int = 0
        allowed_rent :: RT = zero(RT) # FIXME this name
        gross_rent :: RT = zero(RT)
        # might not just be gross-allowed if we model other deductions
        rooms_rent_reduction :: RT = zero(RT) # 
     end

    # -- affordability --
    const AffordMap{T} = Dict{AffordItem,AffordabilityArray{T}} where T <: Real
    export AffordMap, affordability_cost

    @with_kw mutable struct HouseholdResult{RT<:Real}
        income = Incomes.make_a( RT )
         
        bhc_net_income :: RT = zero(RT)
        eq_bhc_net_income :: RT = zero(RT)
        ahc_net_income :: RT = zero(RT)        
        eq_ahc_net_income :: RT = zero(RT)
        
        net_rent :: RT = zero(RT)
        gross_housing_costs :: RT = zero(RT)
        net_housing_costs :: RT = zero(RT)
        all_housing_benefits :: RT = zero(RT)
        gross_income :: RT = zero(RT)

        housing = HousingResult{RT}()
        indirect = IndirectTaxResult{RT}()
        # FIXME note this is at the household level, which makes local income taxes, etc. akward. OK for now.
        local_tax = LocalTaxes{RT}()
        affordability = AffordMap{RT}()
        # household Minimum Income Standard, AHC, £pw: sum over benefit units;
        # NaN unless `settings.do_mis_calculations` (see `MinimumIncomeStandard`)
        mis_ahc :: RT = RT(NaN)
        # 
        # FIXME make this `people` to match the ModelHousehold
        # and adapt the get_benefit_units function 
        #
        bus = Vector{BenefitUnitResult{RT}}(undef,0)
    end

    function get_net_income( hres :: HouseholdResult; target :: TargetBCIncomes ) :: Real
        if target == ahc_hh
            return hres.ahc_net_income
        elseif target == bhc_hh
            return hres.bhc_net_income
        elseif target == total_bens
            return isum(hres.income, BENEFITS )
        elseif target == total_taxes
            return isum(hres.income, INCOME_TAXES)
        end
    end

    """
    Affordability of each housing cost, with the income that goes with it written down
    once, here. Rules:

    * gross costs go with BHC net income *including* HB, DHP and the UC housing element;
    * net costs (after those benefits) go with BHC net income *excluding* them, so the
      help isn't counted twice;
    * the residual measures only make sense for the full housing bill: BHC income minus
      gross housing costs is AHC income, compared with
      - the AHC poverty line, scaled from the couple level (see `TWO_ADS_EQ_SCALES`)
        to this household (`residual_income_level`), and/or
      - the household's Minimum Income Standard (`mis_residual_level`).

    `poverty_line_ahc` is the (2-adult equivalent) AHC line, e.g. `settings.poverty_line_ahc`;
    `mis_line` is the household's MIS plus any costs MIS leaves out that should come off
    income (childcare). Either can be `nothing`, and its measure isn't calculated.
    Measures not asked for, or undefined, are `NaN` - see `calc_affordability_of`.
    """
    function calc_affordability!( 
        hres :: HouseholdResult{T}, 
        hh :: Household,
        poverty_line_ahc :: Union{Real,Nothing};
        mis_line :: Union{Real,Nothing} = nothing ) where T
        pl = isnothing( poverty_line_ahc ) ? T(NaN) :
            poverty_line_ahc * hh.equivalence_scales.oecd_ahc / TWO_ADS_EQ_SCALES.oecd_ahc
        inc = hres.bhc_net_income
        inc_ex_hb = inc - hres.all_housing_benefits
        ratio = (cost_income_ratio,)
        full = (cost_income_ratio,
            (isnothing( poverty_line_ahc ) ? () : (residual_income_level,))...,
            (isnothing( mis_line ) ? () : (mis_residual_level,))... )
        for (item, income, measures) in (
            (aff_gross_rent,          inc,       ratio),
            (aff_net_rent,            inc_ex_hb, ratio),
            (aff_gross_housing_costs, inc,       full),
            (aff_net_housing_costs,   inc_ex_hb, ratio))
            hres.affordability[item] = calc_affordability_of(;
                cost = affordability_cost( hres, hh, item ), income,
                poverty_line = pl, mis_line = something( mis_line, T(NaN) ), measures, T )
        end
    end

    "The cost each `AffordItem` measures."
    function affordability_cost( hres :: HouseholdResult, hh :: Household, item :: AffordItem ) :: Real
        item == aff_gross_rent && return hh.gross_rent
        item == aff_net_rent && return hres.net_rent
        item == aff_gross_housing_costs && return hres.gross_housing_costs
        item == aff_net_housing_costs && return hres.net_housing_costs
        error( "no cost for $item" )
    end

    function to_string( hr :: HouseholdResult, depth=0 )::String
        s = "# Results for Household"
        s *= to_md_table( hr, exclude=[:bus,:income], depth=depth )
        s *= "## HH Income"
        s *= inctostr( hr.income )
        s *= "\n\n"
        for bn in eachindex(hr.bus)
            s *= repeat("#",depth+1)*" Benefit Unit Result $(bn)"
            s *= to_string( hr.bus[bn], depth+1)
        end
        return s
    end

    """
    Test the individual incomes in hhr for some values
    """
    function has_any( hhr :: HouseholdResult, things ... ) :: Bool
        for bu in hhr.bus
            if has_any( bu, things ... )
                return true
            end
        end
        return false
    end

    function total( bur :: BenefitUnitResult{T}, which :: Income ) ::T where T
        t = zero(T)
        for (pid,pers) in bur.pers
            t += pers.income[which]
        end
        return t
    end

    function total( bur :: BenefitUnitResult{T}, which :: IncomeSet ) ::T where T
        t = zero(T)
        for (pid,pers) in bur.pers
            for w in which
                t += pers.income[w]
            end
        end
        return t
    end

    function tozero!( bur :: BenefitUnitResult, which... )
        for (pid,pers) in bur.pers
            # println( pers.income )
            for w in which
                pers.income[w] = 0
            end
        end
    end

    function gross_pension_contributions( pres :: IndividualResult ) :: Real
        p = pres.income[employee_pension_contributions] +
            pres.it.pension_relief_at_source
        return max(0.0, p )
    end

    function gross_pension_contributions( bures :: BenefitUnitResult ) :: Real
        p = 0.0
        for pid in bures.adults
            p += gross_pension_contributions( bu.pers[pid])
        end
        return p;
    end

    function total( hhr :: HouseholdResult{T}, which :: Income ) :: T where T
        t = zero(T)
        for bu in hhr.bus
            t += total( bu, which )
        end
        return t
    end

    function total( hhr :: HouseholdResult{T}, which :: IncomeSet ) :: T where T
        t = zero(T)
        for bu in hhr.bus
            t += total( bu, which )
        end
        return t
    end

    """
    Help with housing costs actually received: HB, DHP and the part of each UC award
    that's for housing. The UC housing element is part of maximum UC, so if the award
    has been tapered (or capped) below it, only the award counts - i.e. housing is
    treated as the last part of UC to be withdrawn.
    """
    function total_housing_benefits( hhr :: HouseholdResult )::Real
       hb = total( hhr, Set([housing_benefit, discretionary_housing_payment]))
       for bu in hhr.bus
           hb += min( bu.uc.housing_element, max( 0, bu.income[universal_credit] ))
       end
       return hb
    end

    function add_to!( wealth :: WealthTaxResult, wealth2 :: WealthTaxResult )
        wealth.weekly_equiv += wealth2.weekly_equiv
        wealth.total_payable += wealth2.total_payable
    end

    function add_to!( ni :: NIResult, ni2 :: NIResult )
        # ni.above_lower_earnings_limit += ni2.above_lower_earnings_limit
        # ni.total_ni += ni2.total_ni
        ni.class_1_primary    += ni2.class_1_primary   
        ni.class_1_secondary  += ni2.class_1_secondary 
        ni.class_2   += ni2.class_2  
        ni.class_3   += ni2.class_3  
        ni.class_4   += ni2.class_4  
        ni.assumed_gross_wage += ni2.assumed_gross_wage    
    end

    function add_to!( it :: ITResult, it2 :: ITResult )
        # it.total_tax += it2.total_tax
        it.taxable_income += it2.taxable_income
        it.adjusted_net_income += it2.adjusted_net_income
        it.total_income += it2.total_income
        it.allowance   += it2.allowance  
                
        it.non_savings_tax += it2.non_savings_tax
        it.non_savings_band += it2.non_savings_band
        it.non_savings_income += it2.non_savings_income
        it.non_savings_taxable += it2.non_savings_taxable
                
        it.savings_tax += it2.savings_tax
        it.savings_band += it2.savings_band
        it.savings_income += it2.savings_income
        it.savings_taxable += it2.savings_taxable
                
        it.dividends_tax += it2.dividends_tax
        it.dividend_band += it2.dividend_band
        it.dividends_income += it2.dividends_income
        it.dividends_taxable += it2.dividends_taxable
                
        it.unused_allowance += it2.unused_allowance
        it.mca += it2.mca
        it.transferred_allowance += it2.transferred_allowance
        it.pension_eligible_for_relief += it2.pension_eligible_for_relief
        it.pension_relief_at_source += it2.pension_relief_at_source
                
        it.personal_savings_allowance += it2.personal_savings_allowance
    end

    """
    This is used to get aggregate taxable income for means-tested benefits;
    we don't really need bu/hh aggregated data in the results record other than total tax
    """
    function aggregate_tax( bu :: BenefitUnitResult{T}; include_children :: Bool = true ) :: Tuple where T
        pids = include_children ? keys( bu.pers ) : bu.adults
        it = ITResult{T}()
        ni = NIResult{T}()
        wealth = WealthTaxResult{T}()
        for pid in pids
            add_to!( it, bu.pers[pid].it )
            add_to!( ni, bu.pers[pid].ni )
            add_to!( wealth, bu.pers[pid].wealth )
        end
        return (it,ni)
    end
    

    function aggregate!( bures :: BenefitUnitResult{T} ) where T
        bures.income .= zero(T)
        for (pid,pers) in bures.pers
            bures.income .+= pers.income            
        end
        bures.net_income = calc_net_income( bures.income )
    end

    """
    FIXME reverse hh and hres here - mutated first!
    """
    function aggregate!( 
        hres :: HouseholdResult{T},
        hh :: Household{T}, 
        settings::Settings ) where T
        hres.income .= zero(T)
        for bu in hres.bus
            aggregate!( bu )
            hres.income .+= bu.income
        end
        hres.bhc_net_income = calc_net_income( hres.income ) 
        hres.bhc_net_income -= total( hres.indirect )
        hres.gross_housing_costs =
            hh.gross_rent + 
            hh.mortgage_interest + 
            hh.other_housing_charges + 
            hh.water_and_sewerage 
        # note this includes all benefits
        hres.gross_income = total( hres, ALL_INCOMES )
        hres.all_housing_benefits = total_housing_benefits( hres )
        # Careful - this could blow up if there was e.g. a mortage benefit
        # or we counted CT/CTB as a housing cost.
        hres.net_rent = max( zero(T), hh.gross_rent - hres.all_housing_benefits )
        # Note we're not counting either Council Tax or CT Rebates
        # on either side here.
        hres.net_housing_costs = max(
            zero(T), hres.gross_housing_costs - hres.all_housing_benefits )
        hres.ahc_net_income = hres.bhc_net_income - 
            hh.gross_rent -
            # hres.income[local_taxes] -
            hh.mortgage_interest -
            hh.other_housing_charges -
            hh.water_and_sewerage
        # if we want to use the poverty line computed during the run, 
        # affordability needs to be computed seperately
        poverty_line = get_default_poverty_line( settings; override_line=eq_ahc_net_income )
        # MIS AHC excludes childcare, so (optionally) it comes off income: here, added to the line
        mis_line = if settings.do_mis_calculations
            hres.mis_ahc + (settings.mis_deduct_childcare ?
                sum( pers.cost_of_childcare for pers in values( hh.people )) : zero(T))
        else
            nothing
        end
        if ! (isnothing( poverty_line ) && isnothing( mis_line ))
            calc_affordability!( hres, hh, poverty_line; mis_line )
        end
        
        # For compatibility with e.g. UKMod, EQ Rate here are relative 
        # to the 2 person level.
        hres.eq_bhc_net_income = hres.bhc_net_income*TWO_ADS_EQ_SCALES.oecd_bhc/hh.equivalence_scales.oecd_bhc
        hres.eq_ahc_net_income = hres.ahc_net_income*TWO_ADS_EQ_SCALES.oecd_ahc/hh.equivalence_scales.oecd_ahc
    end


   function init_benefit_unit_result( T::Type, bu :: BenefitUnit ) :: BenefitUnitResult{T}
        # FIXME add an explicit head/spouse pid here
        bur = BenefitUnitResult{T}()
        bur.adults = bu.adults
        for pid in keys( bu.people )
            bur.pers[pid] = IndividualResult{T}()
            bur.pers[pid].income = map_incomes( bu.people[pid])
            # println( "incomes of $pid set to $(bur.pers[pid].income)")
        end
        return bur
    end

    # create results that mirror some
    # allocation of people to benefit units
    # FIXME remove the type and use where RT
    function init_household_result( hh :: Household{T} ) :: HouseholdResult{T} where T
        bus = get_benefit_units(hh)
        hr = HouseholdResult{T}()
        for bu in bus
            push!( hr.bus, init_benefit_unit_result( T, bu ))
        end
        return hr
    end

    function get_indiv_result( hres :: HouseholdResult, pid :: BigInt  ) :: IndividualResult
        for bu in hres.bus
            if haskey( bu.pers, pid )
                return bu.pers[pid]
            end
        end
        @assert false "no pid $pid in household result"
        ## deliberate fail here
    end
    

    """
    A person's incomes at the start of a calculation: the items in
    `COPIED_FROM_DATA` copied from the data, everything else zero.
    """
    function map_incomes( pers :: Person{T} ) :: IncomesArray{T} where T
        out = make_a( T )
        for i in COPIED_FROM_DATA
            out[i] = pers.income[i]
        end
        return out
    end 
end
