#=
Tests for src/EnumeratedArrays.jl: a fixed-size vector indexed by an @enum.
Self-contained; doesn't need testutils.jl or any data.
=#
using Test
using ScottishTaxBenefitModel
using .EnumeratedArrays
using JSON

# Deliberately non-contiguous, out-of-order enum values: storage should
# follow declaration order, not the integer values.
@enum EATestIncome begin
    ea_wage = 99
    ea_pension = 5
    ea_tax = 900
end

@enum EATestOther ea_x ea_y ea_z

const EA = EnumeratedArray{EATestIncome,Float64}

@testset "EnumeratedArrays" begin

    @testset "construction" begin
        i = EA()
        @test length(i) == 3
        @test i == [0.0, 0.0, 0.0]
        j = EA(ea_wage = 10)
        @test j.ea_wage == 10.0
        @test j == [10.0, 0.0, 0.0]
        k = EA([1.0, 2.0, 3.0])
        @test k.ea_tax == 3.0
        @test_throws DimensionMismatch EA([1.0, 2.0])
        @test_throws KeyError EA(not_a_member = 1.0)
    end

    @testset "indexing" begin
        i = EA()
        i.ea_wage = 99
        @test i[ea_wage] == 99.0
        @test i[1] == 99.0           # position = declaration order
        i[ea_tax] = 7
        @test i[3] == 7.0
        i[2] = 3
        @test i.ea_pension == 3.0
        @test collect(propertynames(i)) == [:ea_wage, :ea_pension, :ea_tax]
        @test_throws KeyError i.not_a_member
    end

    @testset "behaves as an ordinary vector" begin
        i = EA(ea_wage = 10, ea_tax = 2)
        @test sum(i) == 12.0
        @test collect(i) == [10.0, 0.0, 2.0]
        @test [x for x in i] == [10.0, 0.0, 2.0]   # iteration sees every value
        @test eltype(i) == Float64
        a = EA(ea_wage = 2, ea_pension = 3)
        b = EA([2.0, 2.0, 2.0])
        @test a .* b == [4.0, 6.0, 0.0]
        c = copy(a)
        @test c isa EA
        c.ea_wage = 100
        @test a.ea_wage == 2.0                     # copy is independent
        i .= 0
        @test all(iszero, i)
    end

    @testset "arithmetic keeps the type" begin
        a = EA(ea_wage = 10, ea_tax = 2)
        b = EA(ea_wage = 4, ea_pension = 1)
        for r in (a - b, a + b, -a, 2a, a * 2, a / 2, a .* b, a .+ 1, max.(a .- 5, 0), abs.(a - b))
            @test r isa EA
        end
        @test (a - b).ea_wage == 6.0
        @test (a - b).ea_pension == -1.0
        @test (100 * (a - b) ./ 2).ea_tax == 100.0
        # element type follows the result
        ai = EnumeratedArray{EATestIncome,Int}([1, 2, 3])
        @test ai + ai isa EnumeratedArray{EATestIncome,Int}
        @test ai + a isa EA
        @test ai / 2 isa EA
        @test map(x -> x > 1, a) isa EnumeratedArray{EATestIncome,Bool}
        # with a plain vector of the right length: still enumerated
        @test a + [1.0, 1.0, 1.0] isa EA
        @test [1.0, 1.0, 1.0] - a isa EA
        @test_throws DimensionMismatch a + [1.0, 2.0]
        # in place still works, and stays the same object
        c = copy(a)
        c .-= b
        @test c isa EA && c == a - b
        # different enums don't mix
        @test_throws ArgumentError a + EnumeratedArray{EATestOther,Float64}([1.0, 2.0, 3.0])
        # re-wrapping (as older code does) is harmless
        @test EA(a - b) == a - b
        @test EA(ai) == [1.0, 2.0, 3.0]
    end

    @testset "nonzero_pairs" begin
        i = EA(ea_tax = 1, ea_wage = 2)
        @test collect(nonzero_pairs(i)) == [ea_wage => 2.0, ea_tax => 1.0]  # enum order
        @test isempty(collect(nonzero_pairs(EA())))
    end

    @testset "fixed size" begin
        i = EA()
        @test_throws ErrorException push!(i, 1.0)
        @test_throws ErrorException resize!(i, 10)
    end

    @testset "display shows non-zero entries only" begin
        i = EA(ea_wage = 2.5, ea_tax = 1)
        @test repr(i) == "EnumeratedArray{EATestIncome, Float64}(ea_wage = 2.5, ea_tax = 1.0)"
        @test "$i" == repr(i)
        @test eval(Meta.parse(repr(i))) == i      # printed form can be pasted back
        long = repr(MIME"text/plain"(), i)
        @test occursin("2 of 3 non-zero", long)
        @test occursin("ea_wage => 2.5", long)
        @test !occursin("ea_pension", long)
        @test occursin("all 3 zero", repr(MIME"text/plain"(), EA()))
    end

    @testset "JSON round trip" begin
        j = EA(ea_wage = 10, ea_tax = 3)
        s = JSON.json(j)
        @test JSON.parse(s) == Dict("ea_wage" => 10.0, "ea_tax" => 3.0)  # zeros omitted
        @test EA(JSON.parse(s)) == j
    end
end
