module Affordability

using ScottishTaxBenefitModel
using .EnumeratedArrays

#
# start of an Affordability module. See, for example:
# Stark, G. (2009) Assessing the Ability to Pay for the Fees Charged by Charities (Stage 2 Report). Office of the Scottish Charities Regulator (OSCR). Available at: http://www.oscr.org.uk/publications-and-guidance/affordability-report-phase-2/.
# Stark, G. (no date) ‘ASSESSING THE ABILITY TO PAY FOR THE FEES CHARGED BY CHARITIES PHASE 1 REPORT’, p. 36.
#
# The measures are deliberately simple: which income goes with which cost
# (e.g. net rent vs income excluding housing benefits) is the caller's job,
# so the pairing is written down once, where the cost is known.
#

"""
cost_income_ratio: 100*cost/income (a % of income);
residual_income_level: income - cost - poverty_line (£pw; -ive means the cost pushes the household below the line).
"""
@enum AffordabilityMeasures cost_income_ratio residual_income_level
export AffordabilityMeasures, cost_income_ratio, residual_income_level

const AffordabilityArray{T} = EnumeratedArray{AffordabilityMeasures,T} where T<:Real
export AffordabilityArray, calc_affordability_of

"""
Affordability of `cost` given the `income` that matches it. Only the `measures` asked
for are calculated; everything else, and anything undefined (a ratio with zero or
negative income), is `NaN`, not 0, so it can't be mistaken for "perfectly affordable".
Skip `NaN`s when averaging (e.g. `filter(!isnan, ...)`).
"""
function calc_affordability_of(;
    cost :: Real,
    income :: Real,
    poverty_line :: Real = 0.0,
    measures = (cost_income_ratio, residual_income_level),
    T :: Type = Float64 )::AffordabilityArray
    a = AffordabilityArray{T}( fill( T(NaN), length( instances( AffordabilityMeasures ))))
    if (cost_income_ratio in measures) && (income > 0)
        a.cost_income_ratio = 100*cost/income
    end
    if residual_income_level in measures
        a.residual_income_level = income - cost - poverty_line
    end
    return a
end

end # module
