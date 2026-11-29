"""
Where ScotBen's data comes from, decided in one place.

Every dataset is a directory (`scottish-frs-data`, `augdata`, ...) listed in
`Datasets.toml`. Code asks `datadir("augdata")` or `datafile("augdata", "indexes.tab")`
and never builds data paths itself.

`datadir(name)` looks, in order:

 1. **A local data directory**, if one is set on this machine, via `use_local_data(dir)`
    (saved in the active project's `LocalPreferences.toml`) or temporarily with
    `with_local_data(dir) do ... end`. Then the answer is `dir/name` and nothing else is consulted.
    This replaces the old `SCOTBEN_DATA_DEVELOPING`/`SCOTBEN_ARTIFACT_DIR` environment variables.
 2. **Public datasets**: the Julia artifact, downloaded on first use.
 3. **Restricted datasets**: a copy installed with `install_data`/`install_data_from_file`.
    Failing that, a copy already in `~/.julia/artifacts` from the old system (used, never
    downloaded). Failing that, the dataset's synthetic stand-in, with a warning.

`data_status()` prints where each dataset would come from, without downloading anything.
"""
module DataStore

using Pkg.Artifacts: artifact_hash, artifact_exists, artifact_path, ensure_artifact_installed
using Preferences: load_preference, set_preferences!, delete_preferences!
using TOML, SHA, Tar, Downloads, CodecZlib
using UUIDs

export datadir, datafile, data_status, use_local_data, use_installed_data,
    with_local_data, install_data, install_data_from_file

const PKG = parentmodule( @__MODULE__ ) # ScottishTaxBenefitModel; Preferences wants the module
const PKG_UUID = Base.PkgId( PKG ).uuid  # the package's own UUID (Project.toml), not Settings.uuid
const PKG_ROOT = normpath( joinpath( @__DIR__, ".." ))
const DATASETS_TOML = joinpath( PKG_ROOT, "Datasets.toml" )
const ARTIFACTS_TOML = joinpath( PKG_ROOT, "Artifacts.toml" )
const LOCAL_DATA_PREF = "local_data_dir"
# Some datasets are read while the package compiles (e.g. Definitions.LA_NAMES), so
# recompile if the manifest changes.
include_dependency( DATASETS_TOML )

# Datasets.toml, read once, on first use (not at precompile).
const _DATASETS = Ref{Union{Nothing,Dict{String,Any}}}( nothing )
function datasets()::Dict{String,Any}
    if isnothing( _DATASETS[] )
        _DATASETS[] = TOML.parsefile( DATASETS_TOML )
    end
    return _DATASETS[]
end

function entry( name::AbstractString )::Dict{String,Any}
    ds = datasets()
    haskey( ds, name ) || error( "unknown dataset \"$name\"; known: $(join( sort( collect( keys( ds ))), ", " ))" )
    return ds[name]
end

# ---- 1. local data directory -----------------------------------------------

# Temporary override for scripts and tests; takes precedence over the preference.
const _OVERRIDE = Ref{Union{Nothing,String}}( nothing )

"""
The local data directory in force, or `nothing`. Read at run time, so changing it needs
no recompilation.
"""
function local_data_dir()::Union{Nothing,String}
    isnothing( _OVERRIDE[] ) || return _OVERRIDE[]
    return load_preference( PKG, LOCAL_DATA_PREF, nothing )
end

"""
Read all data from `dir/<dataset name>` on this machine from now on: datasets you're
building or testing. Saved in the active project's `LocalPreferences.toml`, so it lasts
between sessions; undo with `use_installed_data()`.
"""
function use_local_data( dir::AbstractString )
    isdir( dir ) || error( "no such directory: $dir" )
    set_preferences!( PKG, LOCAL_DATA_PREF => abspath( dir ); force = true )
    @info "ScotBen data will be read from $(abspath( dir )) (saved in LocalPreferences.toml)"
end

"Stop using a local data directory: back to artifacts and installed data."
function use_installed_data()
    delete_preferences!( PKG, LOCAL_DATA_PREF; force = true )
    @info "ScotBen data will come from artifacts and installed datasets"
end

"Run `f()` reading data from `dir`, for this session only (scripts, tests, data builds)."
function with_local_data( f::Function, dir::AbstractString )
    old = _OVERRIDE[]
    _OVERRIDE[] = abspath( dir )
    try
        return f()
    finally
        _OVERRIDE[] = old
    end
end

# ---- 3. installed restricted data ------------------------------------------

"Where restricted datasets are installed: this package's scratch space in the depot."
restricted_root()::String = joinpath( first( DEPOT_PATH ), "scratchspaces", string( PKG_UUID ), "data" )

installed_dir( name, version ) = joinpath( restricted_root(), "$(name)-v$(version)" )

# The old Artifacts.toml naming; public data still uses it (see Datasets.toml).
artifact_name( name, version ) = "$(name)-unix-v$(version)"

function artifact_hash_for( name, version )
    isfile( ARTIFACTS_TOML ) || return nothing
    return artifact_hash( artifact_name( name, version ), ARTIFACTS_TOML )
end

# ---- the resolver ------------------------------------------------------------

const _WARNED = Set{String}()

"""
(source, path) for dataset `name`. `source` is a short description for `data_status`.
With `download = false` nothing is fetched, and `path` may be `nothing`.
"""
function resolve( name::AbstractString; download::Bool = true )
    e = entry( name )
    version = e["version"]
    ld = local_data_dir()
    if ! isnothing( ld )
        return ( "local directory", joinpath( ld, name ))
    end
    if e["tier"] == "public"
        h = artifact_hash_for( name, version )
        isnothing( h ) && error( "public dataset $name v$version has no entry in Artifacts.toml" )
        if artifact_exists( h )
            return ( "artifact", artifact_path( h ))
        end
        download || return ( "artifact (not yet downloaded)", nothing )
        return ( "artifact", ensure_artifact_installed( artifact_name( name, version ), ARTIFACTS_TOML ))
    end
    # restricted
    d = installed_dir( name, version )
    isdir( d ) && return ( "installed", d )
    h = artifact_hash_for( name, version )
    if ! isnothing( h ) && artifact_exists( h ) # left over from the old system; never downloaded
        return ( "old artifact (already on this machine)", artifact_path( h ))
    end
    syn = get( e, "synthetic", "" )
    howto = "install it with `install_data(\"$name\"; token=...)` or `install_data_from_file(path)`"
    if syn == ""
        download || return ( "NOT INSTALLED", nothing )
        error( "restricted dataset $name v$version isn't installed and has no synthetic stand-in; $howto" )
    end
    if download && !( name in _WARNED )
        push!( _WARNED, name )
        @warn "restricted dataset $name isn't installed: using synthetic $syn instead. To use the real data, $howto."
    end
    src, path = resolve( syn; download = download )
    return ( "NOT INSTALLED: synthetic $syn ($src)", path )
end

"Directory holding dataset `name`, e.g. `datadir(\"scottish-frs-data\")`."
datadir( name::AbstractString )::String = resolve( name )[2]

"Path of one file in a dataset, e.g. `datafile(\"augdata\", \"indexes.tab\")`."
datafile( name::AbstractString, file::AbstractString )::String = joinpath( datadir( name ), file )

"Print where each dataset would come from. Downloads nothing."
function data_status( io::IO = stdout )
    ld = local_data_dir()
    println( io, "ScotBen data. Local data directory: ", something( ld, "none" ))
    println( io, "Restricted data installs go in: ", restricted_root(), "\n" )
    for name in sort( collect( keys( datasets() )))
        e = entry( name )
        src, path = resolve( name; download = false )
        println( io, rpad( name, 32 ), rpad( e["tier"], 11 ), rpad( "v" * e["version"], 8 ), src )
        isnothing( path ) || println( io, " "^51, path )
    end
end

# ---- installing restricted data ----------------------------------------------

"""
Install a restricted dataset from a `.tar.gz` you've been given (e.g. downloaded in a
browser, which security software tends to allow). `name` and `version` default to those
in a file name like `scottish-frs-data-v0.1.7.tar.gz`. The file's sha256 is checked against
`Datasets.toml` when one is recorded there.
"""
function install_data_from_file( file::AbstractString; name = nothing, version = nothing )
    isfile( file ) || error( "no such file: $file" )
    if isnothing( name ) || isnothing( version )
        m = match( r"^(.+)-v(\d+\.\d+\.\d+)\.tar\.gz$", basename( file ))
        isnothing( m ) && error( "can't get name and version from \"$(basename( file ))\"; pass name= and version=" )
        name = something( name, m[1] )
        version = something( version, m[2] )
    end
    e = entry( name )
    e["tier"] == "restricted" || error( "$name is public: it comes from its artifact, not an install" )
    version == e["version"] || @warn "installing $name v$version, but this version of ScotBen expects v$(e["version"])"
    expected = get( e, "sha256", "" )
    got = open( io -> bytes2hex( sha256( io )), file )
    if expected == ""
        @warn "no sha256 recorded for $name in Datasets.toml; can't check the file (got $got)"
    elseif got != expected
        error( "sha256 mismatch for $file: expected $expected, got $got. Not installed." )
    end
    dest = installed_dir( name, version )
    mkpath( restricted_root() )
    tmp = mktempdir( restricted_root() ) # same file system, so the final mv is a rename
    try
        open( file ) do io
            Tar.extract( GzipDecompressorStream( io ), joinpath( tmp, "x" ))
        end
        isdir( dest ) && rm( dest; recursive = true )
        mv( joinpath( tmp, "x" ), dest )
    finally
        rm( tmp; recursive = true, force = true )
    end
    delete!( _WARNED, name )
    @info "installed $name v$version in $dest"
    return dest
end

"""
Download and install a restricted dataset from the access-controlled location in
`Datasets.toml` (or `url`), sending `token` as a bearer token if given.
"""
function install_data( name::AbstractString; token = nothing, url = nothing )
    e = entry( name )
    e["tier"] == "restricted" || error( "$name is public: it is downloaded automatically when needed" )
    url = something( url, get( e, "url", "" ))
    url == "" && error( "no download location for $name. Ask for the file and use install_data_from_file(path)." )
    headers = isnothing( token ) ? Pair{String,String}[] : [ "Authorization" => "Bearer $token" ]
    tmp = joinpath( mktempdir(), "$(name)-v$(e["version"]).tar.gz" )
    Downloads.download( url, tmp; headers = headers )
    return install_data_from_file( tmp; name = name, version = e["version"] )
end

end # module DataStore
