module ScottishTaxBenefitModel
#=

A microsimulation tax benefit model of Scotland.
This is the `parent module` that just imports (and re-exports) all its child modules.

=#
using Random
using Pkg

#
# Seed the random engine
#
Random.seed!( 1 )

include( "EnumeratedArrays.jl" )
export EnumeratedArrays

# Where data comes from: Datasets.toml, artifacts, installed restricted data, local dirs.
include( "DataStore.jl" )
export DataStore

include("Utils.jl" )
export Utils

# The single income enum, its groupings and the income definitions used by
# the tax and benefit calculations (replaces STBIncomes and Definitions.Incomes_Type).
include( "Incomes.jl" ) # after Utils: uses pretty, md_format
export Incomes

include( "Affordability.jl")
export Affordability

include( "Randoms.jl")
export Randoms

include( "Monitor.jl")
export Monitor

include( "TimeSeriesUtils.jl" )
export TimeSeriesUtils

include("Definitions.jl" )
export Definitions

include( "RunSettings.jl" )
export RunSettings

include( "EquivalenceScales.jl")
export EquivalenceScales

include("GeneralTaxComponents.jl" )
export GeneralTaxComponents

include("Uprating.jl" )
export Uprating

include("ModelHousehold.jl" )
export ModelHousehold

include("Weighting.jl" )
export Weighting

include( "WeightingData.jl")
export WeightingData

include( "HistoricBenefits.jl")
export HistoricBenefits

include( "Pensions.jl")
export Pensions

include("HouseholdFromFrame.jl")
export HouseholdFromFrame

include( "ConsumptionData.jl")
export ConsumptionData

include( "LegalAidData.jl" )
export LegalAidData

include( "WealthData.jl" )
export WealthData

include( "SHSData.jl")
export SHSData

include( "FRSHouseholdGetter.jl" )
export FRSHouseholdGetter

include( "MatchingLibs.jl")
export MatchingLibs

include( "ExampleHouseholdGetter.jl" )
export ExampleHouseholdGetter

include("STBParameters.jl" )
export STBParameters

include( "MinimumIncomeStandard.jl" )
export MinimumIncomeStandard

include( "BenefitGenerosity.jl")
export BenefitGenerosity

include( "Intermediate.jl")
export Intermediate

include( "Results.jl")
export Results

include( "CrudeTakeup.jl")
export CrudeTakeup

include("HouseholdAdjuster.jl" )
export HouseholdAdjuster

include( "DataSummariser.jl")
export DataSummariser

include( "NonMeansTestedBenefits.jl")
export NonMeansTestedBenefits

include("IncomeTaxCalculations.jl" )
export IncomeTaxCalculations

include("NationalInsuranceCalculations.jl" )
export NationalInsuranceCalculations

include("LocalLevelCalculations.jl" )
export LocalLevelCalculations

include("LegacyMeansTestedBenefits.jl" )
export LegacyMeansTestedBenefits

include( "UniversalCredit.jl")
export UniversalCredit

include( "ScottishBenefits.jl")
export ScottishBenefits

include( "BenefitCap.jl" )
export BenefitCap

include( "UCTransition.jl")
export UCTransition

include( "UBI.jl")
export UBI

include( "OtherTaxes.jl")
export OtherTaxes

include( "IndirectTaxes.jl")
export IndirectTaxes

include( "CTR.jl")
export CTR

include( "LegalAidCalculations.jl")
export LegalAidCalculations

include( "CostOfLivingPayments.jl")
export CostOfLivingPayments

include("SingleHouseholdCalculations.jl" )
export SingleHouseholdCalculations

include( "ExampleHelpers.jl")
export ExampleHelpers

include( "BCCalcs.jl")
export BCCalcs

include( "SimplePovertyCounts.jl")
export SimplePovertyCounts

include( "LegalAidOutput.jl")
export LegalAidOutput

include( "SFCBehavioural.jl" )
export SFCBehavioural

include( "STBOutput.jl")
export STBOutput

include( "Runner.jl" )
export Runner

# include( "LegalAidCostsModel.jl")
# export LegalAidCostsModel

include( "TheEqualiser.jl" )
export TheEqualiser

include( "Expenditure.jl")
export Expenditure

include( "HealthRegressions.jl")
export HealthRegressions

include( "LocalWeightGeneration.jl")
export LocalWeightGeneration

function __init__()

end

end
