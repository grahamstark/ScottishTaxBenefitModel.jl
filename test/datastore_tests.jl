#
# Tests for DataStore: where data comes from. Uses only temporary directories and a
# temporary depot, so nothing is installed or downloaded.
#
using Test
using ScottishTaxBenefitModel
using .DataStore
using CodecZlib, Tar

@testset "DataStore" begin

    @testset "manifest" begin
        ds = DataStore.datasets()
        @test ds["augdata"]["tier"] == "public"
        @test ds["scottish-frs-data"]["tier"] == "restricted"
        # every restricted dataset with a synthetic stand-in points at a public dataset
        for (name, e) in ds
            @test e["tier"] in ("public", "restricted")
            syn = get( e, "synthetic", "" )
            syn == "" || @test ds[syn]["tier"] == "public"
        end
        @test_throws ErrorException datadir( "no-such-dataset" )
    end

    @testset "temporary local directory" begin
        mktempdir() do dir
            mkdir( joinpath( dir, "augdata" ))
            p = with_local_data( dir ) do
                datadir( "augdata" )
            end
            @test p == joinpath( dir, "augdata" )
            @test datafile( "augdata", "indexes.tab" ) != joinpath( dir, "augdata", "indexes.tab" ) # override gone
            # restricted data comes from the local directory too, never from elsewhere
            @test with_local_data( () -> datadir( "scottish-frs-data" ), dir ) == joinpath( dir, "scottish-frs-data" )
        end
    end

    @testset "install from file" begin
        mktempdir() do tmp
            # a fake dataset tarball
            src = joinpath( tmp, "src" ); mkdir( src )
            write( joinpath( src, "people.tab" ), "pid\n1\n" )
            tarball = joinpath( tmp, "disability-v$(DataStore.entry( "disability" )["version"]).tar.gz" )
            open( tarball, "w" ) do io
                gz = GzipCompressorStream( io ); Tar.create( src, gz ); close( gz )
            end
            pushfirst!( DEPOT_PATH, joinpath( tmp, "depot" ))
            try
                d = install_data_from_file( tarball )
                @test startswith( d, joinpath( tmp, "depot" ))
                @test read( joinpath( d, "people.tab" ), String ) == "pid\n1\n"
                if isnothing( DataStore.local_data_dir() ) # a local dir would take precedence
                    @test datadir( "disability" ) == d
                end
                # wrong checksum: refused
                e = DataStore.entry( "disability" ); old = e["sha256"]
                e["sha256"] = "00"^32
                @test_throws ErrorException install_data_from_file( tarball )
                e["sha256"] = old
                # public data can't be "installed"
                @test_throws ErrorException install_data( "augdata" )
                # restricted data with no download location: told to use a file
                @test_throws ErrorException install_data( "scottish-frs-data" )
            finally
                popfirst!( DEPOT_PATH )
            end
        end
    end

    @testset "status prints without downloading" begin
        io = IOBuffer()
        data_status( io )
        s = String( take!( io ))
        @test occursin( "augdata", s )
        @test occursin( "scottish-frs-data", s )
    end
end
