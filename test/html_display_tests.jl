#=
Tests for Utils.to_html / html_view: HTML display of arbitrary values.
Needs only the example households, not the FRS data.
=#
using Test
using ScottishTaxBenefitModel
using .Utils: to_html, html_view, html_escape
using .ExampleHelpers
using .Incomes
using .Definitions
using .ModelHousehold: Household, Person

mutable struct HTMLTestNode
    name :: String
    child :: Union{Nothing,HTMLTestNode}
end

struct HTMLTestThing
    label :: String
    amount :: Float64
    count :: Int
    flag :: Bool
    tenure :: Tenure_Type
    nothing_here :: Nothing
    shortvec :: Vector{Int}
    things :: Dict{Symbol,Float64}
    incomes :: IncomesArray{Float64}
end

"tags opened and closed equally often"
balanced( s, tag ) = Base.count( "<$tag", s ) == Base.count( "</$tag>", s )

@testset "to_html" begin

    @testset "simple values" begin
        @test occursin( "1,234,567.89", to_html( 1234567.891 ))
        @test occursin( "-1,234.50", to_html( -1234.5 ))
        @test occursin( "0.001235", to_html( 0.0012346 ))  # 4 significant figures
        @test occursin( ">12345<", to_html( 12345 ))       # integers (ids, years): no separators
        @test occursin( "yes", to_html( true ))
        @test occursin( "none", to_html( nothing ))
        @test occursin( "Private Rented Furnished", to_html( Private_Rented_Furnished ))
        @test occursin( "Private_Rented_Furnished", to_html( Private_Rented_Furnished; pretty_enums=false ))
    end

    @testset "escaping" begin
        @test html_escape( "<b>&\"'" ) == "&lt;b&gt;&amp;&quot;&#39;"
        s = to_html( HTMLTestNode( "<script>alert(1)</script>", nothing ))
        @test ! occursin( "<script>", s )
        @test occursin( "&lt;script&gt;", s )
    end

    @testset "a struct" begin
        inc = IncomesArray{Float64}( wages = 300.0, state_pension = 0.0 )
        t = HTMLTestThing( "x & y", 1500.0, 3, false, Council_Rented, nothing, [1,2,3],
            Dict( :b => 2.0, :a => 0.0 ), inc )
        s = to_html( t )
        @test all( balanced( s, tag ) for tag in ["details", "table", "tr", "div", "summary"] )
        @test occursin( "x &amp; y", s )
        @test occursin( "1,500.00", s )
        @test occursin( "1, 2, 3", s )                 # short vector: one row
        @test occursin( "Council Rented", s )
        @test occursin( "Wages", s )                   # incomes: non-zero entries only
        @test ! occursin( "State Pension", s )
        @test occursin( "<details open>", s )          # outer section open by default
        # hide_zeros drops the zero Dict entry and the zero/false scalars
        z = to_html( t; hide_zeros = true )
        @test occursin( "<th>b</th>", z ) && ! occursin( "<th>a</th>", z )
        @test ! occursin( "Nothing Here", z )          # nothing hidden too
        @test ! occursin( "<th>Count</th>", to_html( t; exclude = [:count] ))
    end

    @testset "loops and limits" begin
        a = HTMLTestNode( "a", nothing )
        b = HTMLTestNode( "b", a )
        a.child = b                                    # a -> b -> a ...
        s = to_html( a )
        @test occursin( "reference back", s )
        @test balanced( s, "details" )
        @test occursin( "more", to_html( collect( 1:500 ); max_items = 10 ))
        deep = HTMLTestNode( "0", nothing )
        for i in 1:20
            deep = HTMLTestNode( string(i), deep )
        end
        @test occursin( "max_depth", to_html( deep; max_depth = 5 ))
    end

    @testset "example households" begin
        for ex in [single_hh, cpl_w_2_children_hh, single_parent_hh]
            hh = get_example( ex )
            s = to_html( hh; exclude = [:onerand] )
            @test all( balanced( s, tag ) for tag in ["details", "table", "tr", "div", "summary"] )
            @test occursin( "People", s )
            @test ! occursin( "Onerand", s )
            v = html_view( hh; hide_zeros = true )
            @test showable( MIME"text/html"(), v )
            @test repr( MIME"text/html"(), v ) == v.html
        end
    end
end
