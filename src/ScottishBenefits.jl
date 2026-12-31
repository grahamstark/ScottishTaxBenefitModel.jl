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

Scottish Discretionary Housing Payment (DHP) used to mitigate the social-rented
sector under-occupancy deduction ('bedroom tax') and, if
`sadj.mitigate_benefit_cap`, the benefit cap reduction. DHP can be used for
other things too, but not so far in this model.

The DHP goes to whoever receives UC or HB in the first benefit unit and is

    min( amount to be mitigated, help with rent actually paid )

- amount to be mitigated: the rooms rent reduction, plus the benefit cap reduction
  if that is mitigated;
- help with rent, HB: the HB award;
- help with rent, UC: `min( UC award, housing element )`, treating the housing
  element as the last part of UC withdrawn as income rises. So DHP tapers
  away with the final part of the UC award, rather than stopping abruptly when
  UC reaches zero. Over that last stretch each £1 of UC lost also loses £1 of
  DHP, which gives marginal rates above 100% over a short range of earnings.
  I believe that is what the rules produce, but have no worked example.

'But for weekly or monthly payments, the amount of a discretionary housing payment
cannot be more than the amount of universal credit or housing benefit that you get
to help with your rent.'
See: https://cpag.org.uk/scotland/welfare-rights/scottish-benefits/discretionary-housing-payments-scotland
and the (now archived) Scottish DHP guidance manual:
https://www.gov.scot/publications/scottish-discretionary-housing-payment-guidance-manual/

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
    if uc > 0
        help_with_rent = min( uc, max( 0.0, bres.uc.housing_element ))
        bres.pers[urep].income[discretionary_housing_payment] = 
            min( target, help_with_rent )
    elseif hb > 0
        bres.pers[hrep].income[discretionary_housing_payment] = 
            min( target, hb )
    end
end # func

end # module 
