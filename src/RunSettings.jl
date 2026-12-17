module RunSettings
    #
    # This module contains things needed to control one run e.g. the output destination, number of households to use andd so on.
    #
    using Pkg
    using LazyArtifacts
    using LazyArtifacts
    using Parameters
    using Preferences
    using TOML
    using UUIDs
    using SurveyDataWeighting

    using ScottishTaxBenefitModel
    using .Definitions
    using .Incomes
    using .Utils    


    export 
        Settings,
        MT_Routing,
        uc_full,
        lmt_full,
        modelled_phase_in,
        MT_ROUTING_STRS,

        IneqIncomeMeasure, 
        bhc_net_income,
        eq_bhc_net_income,
        ahc_net_income,
        eq_ahc_net_income,
        INEQ_INCOME_MEASURE_STRS,

        DataIncomeSource,
        ds_hbai,
        ds_frs,

        TargetBCIncomes,
        ahc_hh, 
        bhc_hh, 
        total_bens, 
        total_taxes,
        TARGET_BC_INCOMES_STRS,
        main_datasets,
        example_datasets,

        PovertyLineSource,
        POVERTY_LINE_SOURCE_STRS,
        pl_from_official,
        pl_first_sys,
        pl_current_sys,
        pl_pre_computed,

        WeightingStrategy, 
        use_supplied_weights, 
        use_precomputed_weights,
        use_runtime_computed_weights, 
        dont_use_weights, 
        WEIGHTING_STRATEGY_STRS,
        get_default_poverty_line,
        get_all_uk_settings_2023,
        get_data_artifact

        
    @enum TargetBCIncomes ahc_hh bhc_hh total_bens total_taxes
    const TARGET_BC_INCOMES_STRS = Dict([
        ahc_hh => "Net Household Income, After Housing Costs",
        bhc_hh => "Net Household Income, Before Housing Costs",
        total_bens => "Total Benefits Received by the Household",
        total_taxes => "Total Taxes Paid by the Household"] )
        
    @enum MT_Routing uc_full lmt_full modelled_phase_in
    const MT_ROUTING_STRS = Dict([
        uc_full=>"Universal Credit Fully Implemented",
        lmt_full=>"Everyone on Legacy Means Tested Benefits",
        modelled_phase_in => "Modelled Phase in of UC"
    ])

    @enum IneqIncomeMeasure bhc_net_income eq_bhc_net_income ahc_net_income eq_ahc_net_income net_after_indirect_income eq_net_after_indirect_income
    
    const INEQ_INCOME_MEASURE_STRS = Dict([
        eq_bhc_net_income =>"Equivalised Before Housing Costs",
	    bhc_net_income => "Unequivalised Before Housing Costs",
	    ahc_net_income => "Unequivalised After Housing Costs",
	    eq_ahc_net_income => "Equivalised After Housing Costs",
        net_after_indirect_income => "Unequivalised After Housing Costs & Indirect Taxes",
        eq_net_after_indirect_income => "Equivalised After Housing Costs & Indirect Taxes"])
    #
    # Overwrite FRS wages and SE income with 'SPId' HBAI data.
    #
    @enum DataIncomeSource ds_hbai ds_frs 
    
    # An arbitrary poverty line supplied in the settings, 60% of the base sys median income, 60% of the current 
    # sys median income. `pl_current_sys` seems more correct to me, but it's unintuaitive.
    @enum PovertyLineSource pl_from_official pl_first_sys pl_current_sys pl_pre_computed
    const POVERTY_LINE_SOURCE_STRS = Dict([
        pl_pre_computed => "Pre-computed in model value",
        pl_from_official => "Official UK HBAI Line, Uprated",
        pl_first_sys => "Computed as 60% AHC/BHC from 1st parameter system",
        pl_current_sys => "Computed seperately as 60% AHC/BHC from each parameter system"])

    @enum WeightingStrategy begin 
        use_supplied_weights = 1
        use_precomputed_weights = 2
        use_runtime_computed_weights = 3
        dont_use_weights = 4
    end
    const WEIGHTING_STRATEGY_STRS = Dict([
        use_supplied_weights => "Use ONS Suppied weights (DONT DO THIS!)",
        use_precomputed_weights => "Use Pre-computed weights (Only if using default years)",
        use_runtime_computed_weights => "Compute weights ar runtime",
        dont_use_weights => "Don't use weights; count all households as 1"])


    # @enum DatasetType actual_data synthetic_data # FIXME this duplicates `DataSource` in `.Definitions``
    
    #
    # Default settings live in settings/defaults.toml, which ships with the package, so
    # `Settings()` is the same whether ScotBen is the active project or a dependency
    # (Pluto, the web server). They used to be Preferences in Project.toml, which only
    # apply when ScotBen itself is the active project.
    #
    const DEFAULTS_TOML = joinpath( @__DIR__, "..", "settings", "defaults.toml" )
    include_dependency( DEFAULTS_TOML ) # Settings() is called during precompilation
    const _DEFAULTS = Ref{Union{Nothing,Dict{String,Any}}}( nothing )

    """
    Default for setting `key`: from settings/defaults.toml, else `fallback`.
    """
    function setting_default( key :: String, fallback )
        if isnothing( _DEFAULTS[] )
            _DEFAULTS[] = TOML.parsefile( DEFAULTS_TOML )
        end
        return get( _DEFAULTS[], key, fallback )
    end

    # FIXME clear out all the duplications of Scotland in this
    @with_kw mutable struct Settings
        uuid :: UUID = UUID("c2ae9c83-d24a-431c-b04f-74662d2ba07e")
        uid :: Int = 1 # placeholder for maybe a user somewhere
        run_name = setting_default( "default_run_name", "default_run" )
        scotland_full :: Bool = true
        weighting_strategy :: WeightingStrategy = eval( Symbol(setting_default( "weighting_strategy", "use_precomputed_weights" )))
        target_nation :: Nation = eval(Symbol(setting_default("target_nation", "N_Scotland"))) #  N_Scotland
        dump_frames :: Bool = setting_default( "dump_frames", false )
        num_households :: Int = 0
        num_people :: Int = 0
        prices_file = setting_default( "prices_file", "indexes.tab" )
        to_y :: Int = setting_default( "to_y", 2024 )
        to_q :: Int = setting_default( "to_q", 4 )
        output_dir :: String = setting_default( "output_dir", joinpath(tempdir(),"output"))
        do_sfc_behavioural_changes  :: Bool = setting_default( "do_sfc_behavioural_changes", true )
        means_tested_routing :: MT_Routing = eval( Symbol(setting_default( "means_tested_routing", "uc_full" )))
        disability_routing :: MT_Routing = eval( Symbol(setting_default( "disability_routing", "modelled_phase_in" )))
        poverty_line_bhc :: Real = setting_default( "poverty_line_bhc", 0.0 )
        modelled_poverty_line_bhc :: Real = setting_default( "modelled_poverty_line_bhc", 0.0 )
        # AHC line, 2-adult equivalent; used for the residual-income affordability measure
        poverty_line_ahc :: Real = setting_default( "poverty_line_ahc", 0.0 )
        modelled_poverty_line_ahc :: Real = setting_default( "modelled_poverty_line_ahc", 0.0 )
        poverty_line_source :: PovertyLineSource = eval( Symbol(setting_default( "poverty_line_source", "pl_first_sys")))
        ineq_income_measure  :: IneqIncomeMeasure = eval( Symbol(setting_default( "ineq_income_measure", "eq_bhc_net_income" )))
        growth :: Real = 0.02 # for time to exit poverty
        income_data_source :: DataIncomeSource = ds_frs # ds_hbai !! not used
        do_marginal_rates  :: Bool = setting_default( "do_marginal_rates", false )
        do_replacement_rates :: Bool = setting_default( "do_replacement_rates", false )
        replacement_rate_hours :: Int = setting_default( "replacement_rate_hours", 30 )
        # We jam on age 68 here since we don't want changes to pension age
        # in the parameters to affect the numbers of people in
        # mr/rr calculations.
        mr_rr_upper_age :: Int = setting_default("mr_rr_upper_age", 68 )
        target_bc_income :: TargetBCIncomes = eval(Symbol(setting_default("target_bc_income", "ahc_hh" )))
        target_mr_rr_income :: TargetBCIncomes = eval(Symbol(setting_default("target_mr_rr_income", "ahc_hh" )))
        mr_incr = setting_default( "mr_incr", 0.001 )
        requested_threads = setting_default( "requested_threads", 1 )
        impute_employer_pension  :: Bool = setting_default( "impute_employer_pension", true )
        benefit_generosity_estimates_available :: Bool = setting_default( "benefit_generosity_estimates_available", true )
 
        do_health_estimates :: Bool = setting_default( "do_health_estimates", false )
        ## Elliot's email of June 21, 2023
        sf12_depression_limit = setting_default( "sf12_depression_limit", 45.60)
        create_own_grossing :: Bool = setting_default( "create_own_grossing", true) # ?? not needed?
        use_average_band_d :: Bool = setting_default( "use_average_band_d", false)
        included_nations = setting_default( "included_nations", [N_Scotland])
        impute_fields_from_consumption :: Bool = setting_default( "impute_fields_from_consumption", true)
        
        indirect_method :: ExtraDataMethod = eval(Symbol(setting_default( "indirect_method", matching )))
        wealth_method :: ExtraDataMethod = eval(Symbol(setting_default( "wealth_method", matching )))
        
        use_shs :: Bool = setting_default( "use_shs", true )
        do_indirect_tax_calculations :: Bool = setting_default( "do_indirect_tax_calculations", false)
        # Minimum Income Standard (AHC) as an affordability line: see MinimumIncomeStandard, Affordability
        do_mis_calculations :: Bool = setting_default( "do_mis_calculations", false )
        mis_deduct_childcare :: Bool = setting_default( "mis_deduct_childcare", true )
        # household frame column the affordability summaries are grouped by, e.g. tenure_group or tenure
        affordability_by :: Symbol = Symbol( setting_default( "affordability_by", "tenure_group" ))
        
        # legal aid        
        do_legal_aid  :: Bool = setting_default( "do_legal_aid", false )
        legal_aid_probs_data = setting_default( "legal_aid_probs_data", "civil-legal-aid-probs-scotland-2017-2021")
        civil_payment_rate :: Real =  setting_default( "civil_payment_rate", 1.0 )
        aa_payment_rate :: Real = setting_default( "aa_payment_rate", 1.0 )

        export_full_results :: Bool = setting_default( "export_full_results", false)
        do_dodgy_takeup_corrections :: Bool  = setting_default( "do_dodgy_takeup_corrections", false)
        data_source :: DataSource = eval(Symbol(setting_default( "data_source", FRSSource )))
        skiplist = setting_default( "skiplist", "")
        do_local_run :: Bool  = setting_default( "do_local_run", false )
        ccode :: Symbol = Symbol(setting_default( "ccode", "" ))
        # local runs only: scale private renters' rents by PSR council x size relativities
        do_local_rent_scaling :: Bool = setting_default( "do_local_rent_scaling", false )
        local_rent_relativities_file :: String = setting_default( "local_rent_relativities_file", "psr-la-rent-relativities-psr2026.tab" ) # bare name: in augdata
        annual_rent_to_house_price_multiple = setting_default( "annual_rent_to_house_price_multiple", 20.0 )
        included_data_years = setting_default( "included_data_years", Int[] )
        legal_aid_costs_strategy :: LegalAidCostsStrategy = eval(Symbol(setting_default( "legal_aid_costs_strategy", la_individual_costs )))
        #
        # weights
        #
        weight_type = eval(Symbol(setting_default( "weight_type", "bounded_chi_square")))
        lower_multiple = setting_default( "lower_multiple", 0.64 )
        upper_multiple = setting_default( "upper_multiple", 5.9)
        include_institutional_population :: Bool  = setting_default( "include_institutional_population", false )        
        weighting_target_year = setting_default( "weighting_target_year", 2025 )
        weighting_relative_to_ons_weights :: Bool = setting_default( "weighting_relative_to_ons_weights", false )        
    end

    const DEFAULT_SETTINGS = Settings()

    """
    return one of the 4 built-in poverty lines, or nothing if we want to compute our own.
    """
    function get_default_poverty_line( settings :: Settings; override_line :: Union{IneqIncomeMeasure,Nothing}=nothing  )::Union{Real,Nothing}
        line = if isnothing(override_line)
            settings.ineq_income_measure
        else 
            override_line
        end
        return if settings.poverty_line_source == pl_from_official
            if line == eq_bhc_net_income
                settings.poverty_line_bhc
            else 
                settings.poverty_line_ahc
            end
        elseif settings.poverty_line_source == pl_pre_computed
            if line == eq_bhc_net_income
                settings.modelled_poverty_line_bhc
            else 
                settings.modelled_poverty_line_ahc
            end
        else 
            nothing
        end
    end

    """
    The name, as an artifactString of the main dataset artifact e.g.
    'qualified_artifact( uk-frs-data ) and so on.
    """
    function get_data_artifact( settings::Settings )::AbstractString
        return if settings.data_source == FRSSource
            if settings.target_nation == N_Scotland
                qualified_artifact( "scottish-frs-data" )
            elseif settings.target_nation == N_UK
                qualified_artifact( "uk-frs-data" )
            end            
        elseif settings.data_source == ExampleSource
            qualified_artifact( "example_data" )
        elseif settings.data_source == SyntheticSource
            if settings.target_nation == N_Scotland
                qualified_artifact( "scottish-synthetic-data" )
            elseif settings.target_nation == N_UK
                qualified_artifact( "uk-synthetic-data" )
            end            
        end
    end

    function get_artifact(; name::String, source::String, scottish :: Bool )::AbstractString
        scuk = scottish ? "scottish" : "uk"
        # name = get_artifact_name( name )
        return qualified_artifact("$(scuk)-$(source)-$(name)")
    end

    function main_datasets( settings :: Settings ) :: NamedTuple
        artd = get_data_artifact( settings )
        return ( 
            hhlds = joinpath( artd, "households.tab" ),
            people = joinpath( artd, "people.tab" )
        )
    end

    """
    Hacky prebuilt settings for the Northumbria model.
    """
    function get_all_uk_settings_2023()::Settings
        settings = Settings()
        settings.target_nation :: Nation = N_UK
        settings.dump_frames :: Bool = false
        settings.num_households :: Int = 0
        settings.num_people :: Int = 0
        settings.prices_file = "indexes-july-2023.tab"
        settings.to_y :: Int = 2024
        settings.to_q :: Int = 3
        settings.weighting_strategy = use_supplied_weights
        settings.use_average_band_d = true
        settings.benefit_generosity_estimates_available = false
        settings.requested_threads = 4
        settings.impute_employer_pension = false
        settings.included_nations = [N_Scotland,N_England,N_Wales]
        settings.means_tested_routing = modelled_phase_in
        settings.use_shs = false        
        settings.indirect_method = matching
        settings.wealth_method = imputation
        settings.do_indirect_tax_calculations = true
        settings.do_legal_aid = false
        settings.legal_aid_probs_data = ""
        return settings
    end

end
