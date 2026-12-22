# Operations of types' driver, for oracle.jl: types built by small programs, printed (#561).

const LEAVES = Any[Int64, Int8, Float64, Bool, Nothing, Real, Integer, Signed, Any, Union{}, Number, DataType, Union, UnionAll, Core.TypeEq, Core.TypeofBottom]

bytes_of(t) = iszero(t) ? UInt8[] : UInt8.(reverse(digits(t, base = 256)))

# The program's stack of types; throws where building it throws.
function stack_of(t)
    st = Any[]
    for b in bytes_of(t)
        kind, n = b ÷ 16, Int(b % 16)
        if b < 16
            push!(st, LEAVES[b + 1])
        elseif b == 64
            isempty(st) && continue
            push!(st, Type{pop!(st)})
        elseif kind == 1 && 1 <= n <= 4
            length(st) >= n || continue
            xs = st[end-n+1:end]; resize!(st, length(st) - n)
            push!(st, Union{xs...})
        elseif kind == 2 && n <= 4
            length(st) >= n || continue
            xs = st[end-n+1:end]; resize!(st, length(st) - n)
            push!(st, Tuple{xs...})
        elseif kind == 3 && n <= 3
            length(st) >= n + 1 || continue
            xs = st[end-n:end]; resize!(st, length(st) - n - 1)
            push!(st, Tuple{xs[1:n]..., Vararg{xs[end]}})
        end
    end
    st
end

function build(t)
    st = stack_of(t)
    isempty(st) ? nothing : st[end]
end

# The top type's layout, as the driver prints it.
function layout_of(t)
    st = try stack_of(t) catch; return "error" end
    isempty(st) && return "empty"
    x = st[end]
    (isconcretetype(x) && x isa DataType && !(x in (DataType, Union, UnionAll, Core.TypeEq))) || return "none"
    offs = join([string(Int(fieldoffset(x, i))) for i in 1:fieldcount(x)], ",")
    string(sizeof(x), " ", Base.datatype_alignment(x), " ", Base.datatype_npointers(x), " ", offs)
end

# The top type's flags, as three digits.
function flags_of(t)
    st = try stack_of(t) catch; return "error" end
    isempty(st) && return "empty"
    x = st[end]
    string(Int(isconcretetype(x)), Int(Base.isdispatchtuple(x)), Int(isbitstype(x)))
end

# Whether the type below the top is `<:` the top.
function sub_of(t)
    st = try stack_of(t) catch; return "error" end
    length(st) < 2 && return "short"
    st[end-1] <: st[end] ? "true" : "false"
end

include(joinpath(@__DIR__, "specificity.jl"))

# Whether the type below the top is more specific than the top, then the reverse (#638):
# `Base.morespecific`, except where Julia's `<:` departs from set inclusion in a way that changes
# the answer (ADR 0001, case 0005); there, Julia's rules with the fixed `<:` (`specificity.jl`).
function ms_of(t)
    st = try stack_of(t) catch; return "error" end
    length(st) < 2 && return "short"
    a, b = st[end-1], st[end]
    jl = (Base.morespecific(a, b), Base.morespecific(b, a))
    with_julias = (ms_model(a, b, <:), ms_model(b, a, <:))
    with_fixed = (ms_model(a, b, issub_split), ms_model(b, a, issub_split))
    ans = with_fixed == with_julias ? jl : with_fixed
    string(Int(ans[1]), Int(ans[2]))
end

# The program's top type as `repr` prints it, as hex bytes; `error` if building it throws; `empty`.
function normal_of(t)
    u = try build(t) catch; return "error" end
    u === nothing ? "empty" : bytes2hex(codeunits(repr(u)))
end

# Whether the union of the top union's components is itself (`same`); `same` for a type that isn't a
# union.
function idem_of(t)
    u = try build(t) catch; return "error" end
    u === nothing && return "empty"
    u isa Union || return "same"
    Union{Base.uniontypes(u)...} === u ? "same" : "differs"
end

const OPS = Dict(
    # Unions and tuples of builtins, nested, in normal form and printed.
    "normal" => normal_of,
    # Normalizing a normal union's components again gives it back.
    "idem" => idem_of,
    # `<:` on the two types on top.
    "sub" => sub_of,
    # `Base.morespecific` on the two types on top, both ways.
    "ms" => ms_of,
    # The memoized flags: isconcretetype, isdispatchtuple, isbitstype.
    "flags" => flags_of,
    # The top type's layout: size, alignment, pointers, offsets; `none` for none (a kind's isn't modelled).
    "layout" => layout_of,
)
