#=
Tests for src/Incomes.jl: the single income enum, its FRS maps and groupings.
Self-contained; doesn't need testutils.jl or any data.

Imported qualified (`Inc.wages`) because, until the old enums go, its member
names clash with Definitions.Incomes_Type's and runtests.jl includes every
test file into the same module.
=#
using Test
using ScottishTaxBenefitModel
import ScottishTaxBenefitModel.Incomes as Inc

const ALL_MEMBERS = Set( instances( Inc.Income ) )

@testset "Income enum" begin

    @testset "every member is exported" begin
        exported = Set( names( Inc ) )
        @test isempty( [ i for i in ALL_MEMBERS if Symbol(i) ∉ exported ] )
    end

    @testset "base groups partition the enum" begin
        groups = collect( values( Inc.BASE_GROUPS ) )
        # every member in some base group ...
        @test isempty( setdiff( ALL_MEMBERS, union( groups... ) ) )
        # ... and in only one
        @test sum( length, groups ) == length( ALL_MEMBERS )
    end

    @testset "derived groups" begin
        @test Inc.ALL_INCOMES == union( Inc.PRIVATE_INCOMES, Inc.BENEFITS )
        @test Inc.MEANS_TESTED_BENS ⊆ Inc.BENEFITS
        @test Inc.NON_MEANS_TESTED_BENS == setdiff( Inc.BENEFITS, Inc.MEANS_TESTED_BENS )
        @test Inc.LEGACY_MTBS ⊆ Inc.MEANS_TESTED_BENS
        @test Inc.SCOTTISH_BENEFITS ⊆ Inc.BENEFITS
        @test Inc.SICKNESS_ILLNESS ⊆ Inc.BENEFITS
        @test Inc.INCOME_TAXES ⊆ Inc.TAXES
        @test Inc.local_taxes ∉ Inc.INCOME_TAXES
        @test isempty( intersect( Inc.ALL_INCOMES, Inc.DIRECT_TAXES_AND_DEDUCTIONS ) )
        @test isempty( intersect( Inc.HBAI_INCOMES, Inc.HBAI_DEDUCTIONS ) )
        @test Inc.employer_pension_contributions ∉ Inc.DIRECT_TAXES_AND_DEDUCTIONS
    end

    @testset "FRS maps" begin
        # a code is either mapped or deliberately ignored, never both
        @test isempty( intersect( keys( Inc.FRS_BENEFIT_MAP ), keys( Inc.FRS_BENEFITS_IGNORED ) ) )
        # mapped benefits land in income, or are recorded adjustments
        @test all( inc ∈ Inc.ALL_INCOMES || inc ∈ Inc.BENEFIT_ADJUSTMENTS
                   for inc in values( Inc.FRS_BENEFIT_MAP ) )
        @test Inc.FRS_BENEFIT_MAP[112] == Inc.scottish_child_payment
        @test Inc.FRS_BENEFIT_MAP[117] == Inc.adp_daily_living
        @test Inc.FRS_BENEFIT_MAP[62] == Inc.winter_heating_payment
        @test all( inc ∈ Inc.PRIVATE_INCOMES for inc in values( Inc.FRS_ACCOUNT_MAP ) )
        for (uk, scot) in Inc.SCOTTISH_EQUIVALENTS
            @test uk ∈ Inc.BENEFITS && uk ∉ Inc.SCOTTISH_BENEFITS
            @test scot ∈ Inc.SCOTTISH_BENEFITS
        end
    end

    @testset "column names" begin
        @test Inc.income_col( Inc.wages ) == :income_wages
        @test Inc.income_col( Inc.scottish_child_payment ) == :income_scottish_child_payment
    end

    @testset "model API: IncomesArray, isum, IncludedItems" begin
        a = Inc.make_a( Float64 )
        @test length( a ) == Inc.INC_ARRAY_SIZE == length( ALL_MEMBERS )
        @test all( iszero, a )
        a[Inc.wages] = 300.0
        a.income_tax = 40.0
        a[Inc.national_insurance] = 20.0
        a[Inc.child_benefit] = 25.0
        @test Inc.isum( a, [Inc.wages, Inc.child_benefit] ) == 325.0
        @test Inc.isum( a, [Inc.wages]; deducted = [Inc.income_tax] ) == 260.0
        net = Inc.IncludedItems( [Inc.wages, Inc.child_benefit], [Inc.income_tax, Inc.national_insurance] )
        @test net.included isa Inc.IncomeSet
        @test Inc.isum( a, net ) == 265.0
        # NET_COST: benefits paid less taxes collected
        @test Inc.isum( a, Inc.NET_COST ) == 25.0 - 60.0
        # works on a Dict too (all keys present)
        @test Inc.isum( Dict( Inc.wages => 1.0, Inc.avcs => 2.0 ), [Inc.wages, Inc.avcs] ) == 3.0
        @test Inc.any_positive( a, [Inc.avcs, Inc.wages] )
        @test ! Inc.any_positive( a, [Inc.avcs, Inc.state_pension] )
        @test Inc.iname( Inc.pip_daily_living ) == "Pip Daily Living"
        @test Inc.non_zeros( a )[1] == ( "Wages", 300.0 )
        @test length( Inc.non_zeros( a ) ) == 4
        @test occursin( "|**Child Benefit**|", Inc.inctostr( a ))
    end

    @testset "income definitions for taxes and benefits" begin
        # new members not in the old model are tax-free, so taxable income is unchanged
        @test isempty( intersect( Inc.ALL_TAXABLE_INCOME, Inc.IncomeSet([
            Inc.cost_of_living_payment, Inc.job_start_payment, Inc.school_clothing_grant,
            Inc.child_winter_heating_payment, Inc.local_welfare_assistance,
            Inc.troubles_disablement_payment ])))
        @test Inc.wages ∈ Inc.ALL_TAXABLE_INCOME
        @test Inc.dividends ∈ Inc.DIVIDEND_INCOME && Inc.dividends ∉ Inc.NON_SAVINGS_INCOME
        @test isempty( intersect( Inc.NON_SAVINGS_INCOME, Inc.SAVINGS_INCOME ))
        # the benefit cap exemptions don't follow SICKNESS_ILLNESS's new ESA membership
        @test Inc.esa_contributory ∈ Inc.SICKNESS_ILLNESS
        @test Inc.esa_contributory ∉ Inc.BEN_CAP_EXEMPTION_BENEFITS
        @test Inc.adp_daily_living ∈ Inc.BEN_CAP_EXEMPTION_BENEFITS
        @test Inc.jsa_contributory ∈ Inc.UC_CAP_BENEFITS
        @test Inc.jsa_income_based ∈ Inc.LEGACY_CAP_BENEFITS && Inc.jsa_income_based ∉ Inc.UC_CAP_BENEFITS
        @test Inc.working_tax_credit ∈ Inc.LEGACY_MT_INCOME.included
        @test Inc.working_tax_credit ∉ Inc.LEGACY_PC_INCOME
        @test Inc.employee_pension_contributions ∈ Inc.UC_EARNED_INCOME.deducted
    end
end
