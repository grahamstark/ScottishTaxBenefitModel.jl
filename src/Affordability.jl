module Affordability

using ScottishTaxBenefitModel
using .EnumeratedArrays
using .Results

@enum AffordabilityMeasures residual_income_level cost_disposable_ratio cost_gross_ratio
export AffordabilityMeasures, residual_income_level, cost_disposable_ratio, cost_gross_ratio
export calc_affordability_of
#
# start of an Affordability module. See, for example:
# Stark, G. (2009) Assessing the Ability to Pay for the Fees Charged by Charities (Stage 2 Report). Office of the Scottish Charities Regulator (OSCR). Available at: http://www.oscr.org.uk/publications-and-guidance/affordability-report-phase-2/.
# Stark, G. (no date) ‘ASSESSING THE ABILITY TO PAY FOR THE FEES CHARGED BY CHARITIES PHASE 1 REPORT’, p. 36.
#
#

const AffordabilityArray{T} = EnumeratedArray{AffordabilityMeasures,T} where T<:Real

function calc_affordability_of(; 
    cost::T, 
    gross_income :: T, 
    net_income :: T,
    disposable_income :: T, # e.g. after housing costs
    poverty_line :: T )::Affordability_Array{T} where T <: Real
    a = AffordabilityArray{T}()
    if gross_income != 0
        a.gross_cost_ratio = 100*cost/gross_income
    end
    a.residual_income_level = net_income - poverty_line - cost
    if disposable_income != 0
        a.cost_disposable_ratio = 100*cost/disposable_income
    end
    return a
end

#=
   function Calculate_Affordabilities( incs : Income_Measure_Array; poverty_line : Amount; cost : Amount ) return Affordability_Measure_Array is
   measures : Affordability_Measure_Array := ( others=> 999999.99 );   
   begin
      if( incs( gross ) /= 0.0 ) then
         measures( cost_gross_ratio ) :=  100.0 * cost / incs( gross );
      end if;
      measures( residual_income_level ) := incs( net ) - poverty_line - cost;
      if( incs( disposable ) /= 0.0 ) then
         measures( cost_disposable_ratio ) := 100.0 * cost / incs( disposable );
      end if;
      log( income_calcs, "incs( Gross ) " & format_with_commas(incs( gross )) & " incs( net ) " & format_with_commas(incs( net )) & 
         "poverty line " & format_with_commas( poverty_line ) & " disposable " & format_with_commas(measures( cost_disposable_ratio )));
      return measures;
   end Calculate_Affordabilities;

=#

end # module
