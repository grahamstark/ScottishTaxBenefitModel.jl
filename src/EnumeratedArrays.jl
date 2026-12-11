module EnumeratedArrays
#=
A fixed-size vector indexed by the members of an `@enum`, like a Pascal
`array[Colour] of real`:

    @enum Colour red green blue
    a = EnumeratedArray{Colour,Float64}( green = 2.0 )
    a[red] = 1.0;  a.blue = 3.0
    a[green], a.green, a[2]         # all 2.0
    sum(a)                           # 6.0 — it's an ordinary AbstractVector{Float64}

Every member always has a value (zero unless set); there's no separate
"unset" state. Storage follows the enum's declaration order, so the
members' integer values don't affect indexing.

Iteration, sum, map etc. see all the values, like any vector. Use
`nonzero_pairs(a)` to get just the non-zero entries as `member => value`.
Printing shows only the non-zero entries; JSON stores only those too.
=#

using JSON
using JSON: StructUtils

export EnumeratedArray, nonzero_pairs

# ---------------------------------------------------------------------
# Per-enum lookup tables (member => position, name => member), built
# once per enum type the first time it's used.
# ---------------------------------------------------------------------
const _ENUM_META_CACHE = IdDict{DataType,Any}()

function _enum_meta(::Type{E}) where {E<:Enum}
    get!(_ENUM_META_CACHE, E) do
        insts = instances(E)       # declaration order, guaranteed by @enum
        index = Dict{E,Int}(x => i for (i, x) in enumerate(insts))
        symbol = Dict{Symbol,E}(Symbol(x) => x for x in insts)
        (instances = insts, index = index, symbol = symbol)
    end
end

@inline _enum_instances(::Type{E}) where {E<:Enum} = _enum_meta(E).instances
@inline _enum_index(x::E) where {E<:Enum} = _enum_meta(E).index[x]
@inline _enum_from_symbol(::Type{E}, s::Symbol) where {E<:Enum} = _enum_meta(E).symbol[s]

# ---------------------------------------------------------------------
# The type
# ---------------------------------------------------------------------
struct EnumeratedArray{E<:Enum,V} <: AbstractVector{V}
    values :: Vector{V}
    function EnumeratedArray{E,V}(values::Vector{V}) where {E<:Enum,V}
        n = length(_enum_instances(E))
        length(values) == n ||
            throw(DimensionMismatch("$E has $n members but $(length(values)) values given"))
        new{E,V}(values)
    end
end

"""
All zeros, then any keyword arguments set by member name:
`EnumeratedArray{Income,Float64}( wages=300.0, bank_interest=2.5 )`.
"""
function EnumeratedArray{E,V}(; kwargs...) where {E<:Enum,V}
    a = EnumeratedArray{E,V}(zeros(V, length(_enum_instances(E))))
    for (k, v) in kwargs
        a[_enum_from_symbol(E, k)] = v
    end
    return a
end

"""
From a Dict keyed by members, Symbols or Strings (e.g. parsed JSON).
"""
function EnumeratedArray{E,V}(d::AbstractDict) where {E<:Enum,V}
    a = EnumeratedArray{E,V}()
    for (k, v) in d
        a[k isa E ? k : _enum_from_symbol(E, Symbol(k))] = v
    end
    return a
end

# ---------------------------------------------------------------------
# Indexing: by enum member, or by position
# ---------------------------------------------------------------------
Base.getindex(a::EnumeratedArray{E}, x::E) where {E} = getfield(a, :values)[_enum_index(x)]
Base.getindex(a::EnumeratedArray, i::Integer) = getfield(a, :values)[i]
Base.setindex!(a::EnumeratedArray{E}, v, x::E) where {E} = (getfield(a, :values)[_enum_index(x)] = v; a)
Base.setindex!(a::EnumeratedArray, v, i::Integer) = (getfield(a, :values)[i] = v; a)

# Property syntax: a.wages. `values` is reserved for the storage vector, so
# an enum member called `values` would need a[values] instead.
function Base.getproperty(a::EnumeratedArray{E}, s::Symbol) where {E}
    s === :values && return getfield(a, :values)
    return a[_enum_from_symbol(E, s)]
end
Base.setproperty!(a::EnumeratedArray{E}, s::Symbol, v) where {E} = (a[_enum_from_symbol(E, s)] = v)
Base.propertynames(::EnumeratedArray{E}) where {E} = Symbol.(_enum_instances(E))

# ---------------------------------------------------------------------
# Array interface — size is fixed by the enum
# ---------------------------------------------------------------------
Base.size(a::EnumeratedArray) = size(a.values)
Base.IndexStyle(::Type{<:EnumeratedArray}) = IndexLinear()
Base.copy(a::EnumeratedArray{E,V}) where {E,V} = EnumeratedArray{E,V}(copy(a.values))
Base.similar(::EnumeratedArray{E}, ::Type{T}, dims::Dims{1}) where {E,T} =
    EnumeratedArray{E,T}(Vector{T}(undef, dims[1]))

"""
From another EnumeratedArray of the same enum, or any vector of the right length:
copies, converting the values to `V`. Re-wrapping an EnumeratedArray is harmless.
"""
EnumeratedArray{E,V}(a::AbstractVector) where {E<:Enum,V} =
    EnumeratedArray{E,V}(Vector{V}(collect(a)))

# ---------------------------------------------------------------------
# Arithmetic and broadcasting keep the type:
#   a1 - a2, a1 + a2, -a, 2a, a/2, a1 .* a2, max.(a, 0), a .+ 1 ...
# all give an EnumeratedArray over the same enum (element type from the
# result, so Int + Float64 gives Float64). Julia does all of these by
# broadcasting, so a broadcast style is all it takes.
# - Mixed with a plain vector of the right length: still an EnumeratedArray.
# - Two different enums: an error, since the positions don't correspond.
# - Mixed with a matrix: an ordinary Array, as usual.
# ---------------------------------------------------------------------
struct EnumeratedStyle{E} <: Broadcast.AbstractArrayStyle{1} end
EnumeratedStyle{E}(::Val{1}) where {E} = EnumeratedStyle{E}()
EnumeratedStyle{E}(::Val{N}) where {E,N} = Broadcast.DefaultArrayStyle{N}()
Base.BroadcastStyle(::Type{<:EnumeratedArray{E}}) where {E} = EnumeratedStyle{E}()
Base.BroadcastStyle(::EnumeratedStyle{E1}, ::EnumeratedStyle{E2}) where {E1,E2} =
    throw(ArgumentError("can't combine EnumeratedArrays over different enums ($E1 and $E2)"))
Base.similar(bc::Broadcast.Broadcasted{EnumeratedStyle{E}}, ::Type{T}) where {E,T} =
    EnumeratedArray{E,T}(Vector{T}(undef, length(bc)))

for f in (:push!, :append!, :pop!, :popfirst!, :pushfirst!, :resize!, :deleteat!, :insert!)
    @eval Base.$f(::EnumeratedArray, args...; kwargs...) =
        error("$($f) is not supported: an EnumeratedArray's size is fixed by its enum")
end

"""
The non-zero entries as `member => value` pairs, in enum order.
"""
nonzero_pairs(a::EnumeratedArray{E}) where {E} =
    (x => v for (x, v) in zip(_enum_instances(E), a.values) if !iszero(v))

# ---------------------------------------------------------------------
# Display: non-zero entries only.
#   2-arg show  — print, println, string interpolation, @show, repr.
#                 Written as a constructor call, so it can be pasted back.
#   3-arg show  — the REPL and display(): one entry per line.
# ---------------------------------------------------------------------
function Base.show(io::IO, a::EnumeratedArray{E,V}) where {E,V}
    print(io, "EnumeratedArray{", E, ", ", V, "}(")
    join(io, ("$k = $(repr(v))" for (k, v) in nonzero_pairs(a)), ", ")
    print(io, ")")
end

function Base.show(io::IO, ::MIME"text/plain", a::EnumeratedArray{E,V}) where {E,V}
    nz = collect(nonzero_pairs(a))
    print(io, "EnumeratedArray{", E, ", ", V, "}: ")
    if isempty(nz)
        print(io, "all ", length(a), " zero")
        return
    end
    print(io, length(nz), " of ", length(a), " non-zero")
    w = maximum(length(string(k)) for (k, _) in nz)
    for (k, v) in nz
        print(io, "\n  ", rpad(string(k), w), " => ")
        show(IOContext(io, :compact => true), v)
    end
end

# ---------------------------------------------------------------------
# JSON: an object of the non-zero entries keyed by member name.
#   JSON.json(a)                              => {"wages":300.0}
#   EnumeratedArray{E,V}( JSON.parse(str) )   => back again
# (JSON.jl 1.x customises output via StructUtils.lower, not JSON.lower.)
# ---------------------------------------------------------------------
StructUtils.lower(::JSON.JSONStyle, a::EnumeratedArray) =
    Dict(string(k) => v for (k, v) in nonzero_pairs(a))

end # module
