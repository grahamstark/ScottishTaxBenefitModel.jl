using ScottishTaxBenefitModel
using Observables
using .STBOutput
using .Definitions
using .RunSettings
using .GeneralTaxComponents
using .STBParameters
using .Runner: do_one_run
using .RunSettings
using .Utils
using .Monitor: Progress
using .ExampleHelpers

using DataFrames
using Test


settings = RunSettings.get_all_uk_settings_2023()
settings.do_marginal_rates = false
settings.poverty_line_bhc=100.0 # arbit

# observer = Observer(Progress("",0,0,0))
tot = 0
obs = Observable( Progress(settings.uuid,"",0,0,0,0))
of = on(obs) do p
    global tot
    println(p)

    tot += p.step
    # println(tot)
end

@testset "basic gain lose tests" begin
    change = [10,2,4,5,3]
    change_bhc = [5,6,7,8,9]
    w = [200,300,200,100,100]
    people = [2,2,2,2,2]
    weighted_people = w .* people
    weighted_bhc_change = w .* change_bhc
    people_weighted_change = weighted_people .* change
    people_weighted_pre_income = weighted_people .* change # FIXME not really
    people_weighted_post_income = weighted_people .* change # FIXME not really
    d = DataFrame(
        weight                 = w,
        change                 = change,
        i                      = [1,1,2,2,2],
        pct_change             = zeros(5),
        people_weighted_change = people_weighted_change,
        weighted_bhc_change    = weighted_bhc_change,
        hh_type                 = people,
        people_weighted_pre_income = people_weighted_pre_income,
        people_weighted_post_income = people_weighted_post_income,
        weighted_people        = weighted_people )
    nrows,ncols = size(d)
    d.data_year .= 888
    d.hid .= BigInt.(rand(Int, nrows ))
    d.weighted_pre_income = d.weight.*d.i
    d.weighted_post_income = d.weight.*d.i
    ogl,exgl = STBOutput.one_gain_lose( d, :i )
    println(ogl)
    # NOTE the 1:end-1 stuff here is beacuse I've added an extra totals row & can't be bothered changing the tests,
    # whicb were pre-totals
    @test ogl.total_transfer[1:2] ≈ [sum(weighted_bhc_change[1:2])*WEEKS_PER_YEAR/1_000_000, sum(weighted_bhc_change[3:5])*WEEKS_PER_YEAR/1_000_000]
    # FIXME @test ogl.avch[1:end-1] ≈ [5.2,4.0]
    @test sum( ogl."No Change"[1:end-1]) == 0
    @test sum( ogl."Gain £1.01-£10"[1:end-1] ) == sum(d.weighted_people)
    @show exgl 

    d.change = [-20,-10,0,9,88]
    ogl,exgl = STBOutput.one_gain_lose( d, :i )
    @test sum( ogl."No Change"[1:end-1]) == 400 # skip totals row
    @test sum( ogl."Lose £10.01+"[1:end-1]) == 400
    @test sum( ogl."Gain £10.01+"[1:end-1]) == 200
    println(ogl)
    @show exgl 
end

function avs(x::AbstractMatrix):Real
    s = 0
    nr,nc = size(x)
    for i in 2:nr
        s += sum(x[i,2:nc-1])*x[i,nc]
    end
    s *= 1000*365.25/7
end


@testset "gain/lose on real data" begin



end
