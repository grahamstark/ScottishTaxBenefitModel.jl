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
end
