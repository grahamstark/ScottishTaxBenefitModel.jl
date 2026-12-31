module ScottishBenefits
#=
# This module is a holder for all the Scotland-specific 
# benefits - currently SCP and bedroom tax 
# mitigation,
=#
using ScottishTaxBenefitModel
using .ModelHousehold: 
    BenefitUnit,
    Household, 
    Person,
    count,
    get_head,
    get_spouse,
    le_age
    
using .STBParameters: 
    ScottishChildPayment,
    ScottishAdjustments
using .GeneralTaxComponents:do_stepped_tax_calculation
using .Incomes
using .Definitions

using .Intermediate 
using .Results: BenefitUnitResult, HouseholdResult, has_any

export calc_scottish_child_payment!, 
    calc_bedroom_tax_mitigation!

function calc_scottish_child_payment!( 
    benefit_unit_result :: BenefitUnitResult,
    benefit_unit        :: BenefitUnit,
    intermed            :: MTIntermediate,
    scpsys              :: ScottishChildPayment )
    if scpsys.abolished
        return
    end
    scp = 0.0
    bu = benefit_unit
    bur = benefit_unit_result # shortcuts 
    # apply a SCP-only child number limit
    num_applicable_children = min(scpsys.max_num_children, length(bu.children))
    if( num_applicable_children > 0 ) && has_any( bur, scpsys.qualifying_benefits... )
        scp = 0.0
        for p in bu.children[1:num_applicable_children]
            ch = bu.people[p]
            scp += do_stepped_tax_calculation(;
            taxable=ch.age,
            rates=scpsys.amounts,
            bands=scpsys.maximum_ages,
            fixed_sum=true).due
        end
        # scp = nkids * scpsys.amount
        spouse = get_spouse( bu )
        target_pid = BigInt(-1)
        if spouse === nothing
            target_pid = get_head( bu ).pid
        else 
            target_pid = spouse.pid
        end
        bur.pers[target_pid].income[scottish_child_payment] = scp
    end
end

"""
    calc_bedroom_tax_mitigation!( hr, hh, sadj = ScottishAdjustments() )

Scottish Discretionary Housing Payment (DHP) mitigating the social-rented sector
under-occupancy deduction ('bedroom tax') and, if `sadj.mitigate_benefit_cap`,
the benefit cap reduction. DHP can be used for other things too (earnings taper,
non-dependant deductions, LHA shortfalls: all at the council's discretion,
guidance 2.4), but not so far in this model.

Following the Scottish DHP guidance manual 2025 (text in docs/dhp-guidance-2025.txt):

- eligibility is all or nothing: there must be HB, or a UC award that includes
  an amount for rent (4.1, 11.3). So the DHP stops, in full, when UC or HB runs out;
  that is a real notch in the budget constraint, not a modelling error;
- bedroom tax: the whole shortfall is mitigated (5.2);
- benefit cap: up to the lower of the amount removed by the cap and total housing
  costs (6.5, 8.2). Housing costs can include energy and service charges in cap
  cases (6.6); the model has no figures for those, so gross rent stands in for them;
- the DHP must not duplicate HB/UC already paid towards housing costs (8.3). With
  the amount limited as above, that never binds: HB/UC + DHP <= rent.

So `DHP = min( rooms reduction + cap reduction, gross rent )` while eligible.
The DHP goes to whoever receives UC or HB in the first benefit unit.

Call after the benefit cap, since that changes both UC/HB and the cap reduction.
"""
function calc_bedroom_tax_mitigation!( 
    hr    :: HouseholdResult, 
    hh    :: Household,
    sadj  :: ScottishAdjustments = ScottishAdjustments() )
    bres = hr.bus[1]
    hrep = bres.legacy_mtbens.hb_recipient
    urep = bres.uc.recipient
    hb = hrep > 0 ? bres.pers[hrep].income[housing_benefit] : 0.0
    uc = urep > 0 ? bres.pers[urep].income[universal_credit] : 0.0
    # only social renters have a rooms rent reduction (see LocalLevelCalculations)
    target = hr.housing.rooms_rent_reduction + 
        (sadj.mitigate_benefit_cap ? bres.bencap.reduction : 0.0)
    if target <= 0
        return
    end
    dhp = min( target, hh.gross_rent )
    if uc > 0 && bres.uc.housing_element > 0
        bres.pers[urep].income[discretionary_housing_payment] = dhp
    elseif hb > 0
        bres.pers[hrep].income[discretionary_housing_payment] = dhp
    end
end # func

end # module 
