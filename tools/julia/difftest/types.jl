# Operations of types' driver, for oracle.jl: types built by small programs, printed (#561).

const LEAVES = Any[Int64, Int8, Float64, Bool, Nothing, Real, Integer, Signed, Any, Union{}, Number, DataType, Union, UnionAll, Core.TypeEq, Core.TypeofBottom]


# Operands come as their hex (oracle.jl's `RAW_OPERANDS`), read two digits to a byte as the driver's
# `hex_bytes` reads them: a leading `00` stays, an odd count reads as if led by `0`, and input that isn't
# hex is `error` (#1657). Each operation below takes the program's bytes.
const RAW_OPERANDS = true
prog_bytes(w) = (h = isodd(length(w)) ? "0" * w : w; all(isxdigit, h) ? hex2bytes(h) : nothing)

# The program's stack of types; throws where building it throws.
stack_of(t) = stack_from(t)

function stack_from(bs)
    st = Any[]
    for b in bs
        kind, n = b ÷ 16, Int(b % 16)
        if b < 16
            push!(st, LEAVES[b + 1])
        elseif b == 66
            push!(st, UnitRange{Int64})
        elseif b == 64
            isempty(st) && continue
            push!(st, Type{pop!(st)})
        elseif b == 65
            isempty(st) && continue
            push!(st, Core.TypeEgal{pop!(st)})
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

# The top type's `objectid`, `jl_type_hash` and `hash` (#1610), in decimal.
function thash_of(t)
    st = try stack_of(t) catch; return "error" end
    isempty(st) && return "empty"
    x = st[end]
    string(objectid(x), " ", Base._jl_type_hash(x), " ", hash(x))
end

# Whether the type below the top is `<:` the top.
function sub_of(t)
    st = try stack_of(t) catch; return "error" end
    length(st) < 2 && return "short"
    st[end-1] <: st[end] ? "true" : "false"
end

# The intersection of the type below the top and the top, printed, in hex (#691).
function meet_of(t)
    st = try stack_of(t) catch; return "error" end
    length(st) < 2 && return "short"
    bytes2hex(codeunits(repr(typeintersect(st[end-1], st[end]))))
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

# What a call runs (#640): the first byte is `n`; the rest is a program whose top type is the call's,
# and the `n` below it the signatures. Each is defined, in order, as a method of a fresh function, and
# `which` finds the call's method in the newest world: `runs k` for the `k`th definition (from 0),
# else `ambiguous` if some method applies (as `showerror` tells), else `none`.
function dispatch_of(t)
    bs = t
    isempty(bs) && return "short"
    n = Int(bs[1])
    st = try stack_from(bs[2:end]) catch; return "error" end
    length(st) < n + 1 && return "short"
    sigs, ct = st[end-n:end-1], st[end]
    name = gensym("dispatch")
    f = Core.eval(Main, :(function $name end))
    index = Dict{Method,Int}()
    for (k, s) in enumerate(sigs)
        istuple(s) || return "bad"
        ps = collect(s.parameters)
        args = [Symbol("a", i) for i in eachindex(ps)]
        decl = [p isa Core.TypeofVararg ? :($(args[i])::$(p.T)...) : :($(args[i])::$p) for (i, p) in enumerate(ps)]
        before = Set(methods(f))
        Core.eval(Main, :($name($(decl...)) = $k))
        new = [m for m in methods(f) if !(m in before)]
        length(new) == 1 || return "bad"
        index[new[1]] = k - 1
    end
    istuple(ct) || return "bad"
    T = Tuple{ct.parameters...}
    m = try which(f, T) catch; nothing end
    m === nothing && return isempty(Base.methods_including_ambiguous(f, T)) ? "none" : "ambiguous"
    string("runs ", index[m])
end

# `wdispatch` (#1234): `n` (1 or 2), the binders' bound codes (as `subenv`'s), `m`, a closed program whose
# top is a call's type and the `m` below it signatures without binders, 255, and an open program for a
# `where` signature's body (as `subenv`'s). The `where` signature is defined first, then the others in
# order, each as a method of a fresh function; `which` finds the call's method in the newest world:
# `runs k` for the `k`th definition (from 0), with, for the `where` one, its static parameters
# (`jl_type_intersection_with_env`, each in hex); else `ambiguous` if some method applies (the call's
# type under its signature), else `none`; `open` where Julia leaves a static parameter undetermined, which any answer
# agrees with; `bad` where a signature or the call isn't a tuple, or a definition fails.
# A type as an expression that builds it, its variables by name (`print` may write an alias in their place).
# In this Julia `Type{T}` isn't a `DataType` (it is a `Core.TypeEq`), so it is written as `Type{…}`.
type_expr(t) = t isa TypeVar ? t.name :
    t isa Core.TypeofVararg ? Expr(:curly, Vararg, type_expr(t.T)) :
    t isa Union ? Expr(:curly, Union, map(type_expr, Base.uniontypes(t))...) :
    t isa UnionAll ? Expr(:where, type_expr(t.body), Expr(:comparison, t.var.lb, :<:, t.var.name, :<:, t.var.ub)) :
    Base.isType(t) ? Expr(:curly, Type, type_expr(t.parameters[1])) :
    t isa DataType && !isempty(t.parameters) ? Expr(:curly, t.name.wrapper, map(type_expr, t.parameters)...) : t

function wdispatch_of(bs)
    isempty(bs) && return "error"
    n = Int(bs[1])
    sep = findfirst(==(0xff), bs)
    (1 <= n <= 2 && sep !== nothing && sep >= 3 + n) || return "error"
    m = Int(bs[2+n])
    st = try stack_from(bs[3+n:sep-1]) catch; return "error" end
    length(st) < m + 1 && return "short"
    sigs, ct = st[end-m:end-1], st[end]
    vars = binders_of(bs[2:1+n])
    body = open_body(bs[sep+1:end], vars)
    body === nothing && return "error"
    (istuple(body) && all(istuple, sigs) && istuple(ct)) || return "bad"
    name = gensym("wdispatch")
    f = Core.eval(Main, :(function $name end))
    # The `where` signature as an expression: its variables by name, so the definition binds them.
    wheres = [Expr(:comparison, v.lb, :<:, v.name, :<:, v.ub) for v in vars]
    texts = Any[type_expr(p isa Core.TypeofVararg ? p.T : p) for p in body.parameters]
    index = Dict{Method,Int}()
    for (k, s) in enumerate(Any[body; sigs])
        ps = collect(s.parameters)
        args = [Symbol("a", i) for i in eachindex(ps)]
        ts = k == 1 ? texts : Any[p isa Core.TypeofVararg ? p.T : p for p in ps]
        decl = [p isa Core.TypeofVararg ? :($(args[i])::$(ts[i])...) : :($(args[i])::$(ts[i])) for (i, p) in enumerate(ps)]
        call = Expr(:call, name, decl...)
        before = Set(methods(f))
        ok = try
            # A binder that the signature doesn't mention draws lowering's warning, on standard error.
            redirect_stderr(devnull) do
                Core.eval(Main, Expr(:(=), k == 1 ? Expr(:where, call, wheres...) : call, k))
            end
            true
        catch
            false
        end
        ok || return "bad"
        new = [x for x in methods(f) if !(x in before)]
        length(new) == 1 || return "bad"
        index[new[1]] = k - 1
    end
    T = Tuple{ct.parameters...}
    meth = try which(f, T) catch; nothing end
    # The call's type may be abstract (`Tuple{Int64, Real}`): a method applies if the call's type is
    # under its signature, not where they only meet, as `methods_including_ambiguous` finds.
    meth === nothing && return any(x -> Tuple{typeof(f), ct.parameters...} <: x.sig, methods(f)) ? "ambiguous" : "none"
    k = index[meth]
    k == 0 || return string("runs ", k)
    env = collect(ccall(:jl_type_intersection_with_env, Any, (Any, Any), Tuple{typeof(f), ct.parameters...}, meth.sig)[2])
    (length(env) == n && all(x -> x isa Type, env)) || return "open"
    join(["runs 0"; [bytes2hex(codeunits(repr(x))) for x in env]], " ")
end

# A value built by the program, and `repr(typeof(v))` in hex (#652): bytes 0 to 4 push `1`, `1.0`,
# `true`, `nothing`, `1:3`, and 5 to 9 the types `Int64`, `Union{}`, `Union{Bool, Int64}`, `Type{Int64}` and
# `Tuple{Int64}` (#1004); `32 + n` makes a tuple of the top `n`.
function typeof_of(t)
    st = Any[]
    for b in t
        if b <= 9
            push!(st, Any[1, 1.0, true, nothing, 1:3, Int64, Union{}, Union{Bool, Int64}, Type{Int64}, Tuple{Int64}][b + 1])
        elseif 32 <= b <= 36
            n = Int(b - 32)
            length(st) >= n || continue
            xs = st[end-n+1:end]; resize!(st, length(st) - n)
            push!(st, Tuple(xs))
        end
    end
    isempty(st) ? "empty" : bytes2hex(codeunits(repr(typeof(st[end]))))
end

# The structs of `Main` that `vhash`'s programs build (#1652), as the driver declares them.
struct P; x::Int; y::Bool; end
struct Q; x; end
struct R; x::Int; y::Float64; end
struct E; end
struct U; x::Union{Int,Nothing}; end

# A value built by the program, and its `objectid`, `hash(v)` and `hash(v, 7)` (#1652); `none` for a hash
# Verne doesn't model (a range's, an array's). Bytes 0 to 9 push `typeof_of`'s leaves, 10 to 21 the
# values below; `32 + n` makes a tuple of the top `n`, and 40 wraps the top in `Q`.
const VHASH_LEAVES = Any[1, 1.0, true, nothing, 1:3, Int64, Union{}, Union{Bool, Int64}, Type{Int64}, Tuple{Int64},
    -1, false, -0.0, :a, +, P(1, true), R(1, 2.0), E(), U(1), U(nothing), 1.5, :b]
has_range(v) = v isa AbstractRange || (v isa Tuple && any(has_range, v))
function vhash_of(t)
    st = Any[]
    for b in t
        if b <= 21
            push!(st, VHASH_LEAVES[b + 1])
        elseif b == 40
            isempty(st) || push!(st, Q(pop!(st)))
        elseif 32 <= b <= 36
            n = Int(b - 32)
            length(st) >= n || continue
            xs = st[end-n+1:end]; resize!(st, length(st) - n)
            push!(st, Tuple(xs))
        end
    end
    isempty(st) && return "empty"
    v = st[end]
    # A tuple's hash goes through its elements', and a range's is an array's; a `Q`'s is by `objectid`.
    hr = has_range(v)
    string(objectid(v), " ", hr ? "none" : hash(v), " ", hr ? "none" : hash(v, UInt(7)))
end

# The program's top type as `repr` prints it, as hex bytes; `error` if building it throws; `empty`.
function normal_of(t)
    u = try build(t) catch; return "error" end
    u === nothing ? "empty" : bytes2hex(codeunits(repr(u)))
end

# Whether the union of the top union's components is itself (`same`), by `===`; `same` for a type that
# isn't a union. It need not be: a merged `Vararg` tuple can cover a component kept before it, or sit
# out of order, and the second pass drops or sorts it; the two are still `==` (#588).
function idem_of(t)
    u = try build(t) catch; return "error" end
    u === nothing && return "empty"
    u isa Union || return "same"
    Union{Base.uniontypes(u)...} === u ? "same" : "differs"
end

# `subenv` (#1230): `n` binders with bound codes (0 none, 1 `<:Integer`, 2 `>:Integer`), a closed
# program for `a`, 255, and an open program for the body (leaves, binder `k` as 80 + k, unions of 2 to 4,
# tuples, `Vararg` tuples, `Type{top}` as 64 and `AbstractVector{top}` as 96). `yes` and the static parameters Julia's method matching
# finds (`jl_type_intersection_with_env`), each in hex; `no` where `a <: b` is false; `open` where Julia
# leaves a parameter undetermined, which any answer agrees with.
function subenv_of(t)
    q = subenv_query(t)
    q isa Tuple || return q
    a, u, n, body = q
    a <: u || return "no"
    # A bare binder as the body, `f(::T) where T`: the intersection simplifies it away, while a call
    # binds `T` to the argument's type, or leaves it undefined where that type is outside its bounds.
    if body isa TypeVar
        return n == 1 && body.lb <: a <: body.ub ? "yes " * bytes2hex(codeunits(repr(a))) : "open"
    end
    env = collect(ccall(:jl_type_intersection_with_env, Any, (Any, Any), a, u)[2])
    (length(env) == n && all(x -> x isa Type, env)) || return "open"
    join(["yes"; [bytes2hex(codeunits(repr(x))) for x in env]], " ")
end

# A `subenv` program's query, `(a, b, n, body)`, or `"error"` where it doesn't read (also used by
# tests/conformance/subtype/cases.jl, to check that a case's driver line poses it).
function subenv_query(bs)
    isempty(bs) && return "error"
    n = Int(bs[1])
    sep = findfirst(==(0xff), bs)
    (1 <= n <= 2 && sep !== nothing && sep >= 2 + n) || return "error"
    st = try stack_from(bs[2+n:sep-1]) catch; return "error" end
    isempty(st) && return "error"
    a = st[end]
    vars = binders_of(bs[2:1+n])
    body = open_body(bs[sep+1:end], vars)
    body === nothing && return "error"
    u = try foldr((v, x) -> UnionAll(v, x), vars; init = body) catch; return "error" end
    (a, u, n, body)
end

# A run of binders by their bound codes, outermost first: 0 none, 1 `<:Integer`, 2 `>:Integer`, 3
# `Int64<:T<:Int64` (#1385); unions of arms (#1518): 4 `<:Union{Int64,Float64}`, 5
# `<:Union{DataType,UnionAll}`, 6 `<:Union{Int64,Bool,Float64}`.
const BOUNDS = Dict(1 => (Union{}, Integer), 2 => (Integer, Any), 3 => (Int64, Int64), 4 => (Union{}, Union{Int64,Float64}),
    5 => (Union{}, Union{DataType,UnionAll}), 6 => (Union{}, Union{Int64,Bool,Float64}))
function binders_of(codes)
    vars = Any[]
    for (k, code) in enumerate(codes)
        lb, ub = get(BOUNDS, code, (Union{}, Any))
        push!(vars, TypeVar(Symbol("T", k), lb, ub))
    end
    vars
end

# An open program's top type, binder `k` as 80 + k (`vars`, outermost first): leaves, unions of 2 to 4,
# tuples, `Vararg` tuples, `Type{top}` as 64 and `AbstractVector{top}` as 96; `nothing` where it doesn't read.
function open_body(bs, vars)
    n = length(vars)
    os = Any[]
    # Inner binders (#1518): 112 + c opens one with bound code `c`, 79 is the innermost open one, 127
    # closes it over the top; a program that leaves one open doesn't read.
    inner = TypeVar[]
    for b in bs
        kind, m = b ÷ 16, Int(b % 16)
        if b < 16
            push!(os, LEAVES[b + 1])
        elseif b == 66
            push!(os, UnitRange{Int64})
        elseif 80 <= b < 80 + n
            push!(os, vars[b - 79])
        elseif 112 <= b <= 118
            push!(inner, binders_of([b - 112])[1])
            inner[end] = TypeVar(Symbol("U", length(inner)), inner[end].lb, inner[end].ub)
        elseif b == 79
            isempty(inner) || push!(os, inner[end])
        elseif b == 127
            (isempty(inner) || isempty(os)) && continue
            v = pop!(inner)
            push!(os, UnionAll(v, pop!(os)))
        elseif b == 96
            isempty(os) && return nothing
            push!(os, AbstractVector{pop!(os)})
        elseif b == 64
            isempty(os) && return nothing
            push!(os, Type{pop!(os)})
        elseif kind == 1 && 2 <= m <= 4
            length(os) >= m || continue
            xs = os[end-m+1:end]; resize!(os, length(os) - m)
            push!(os, Union{xs...})
        elseif kind == 2 && m <= 4
            length(os) >= m || continue
            xs = os[end-m+1:end]; resize!(os, length(os) - m)
            push!(os, Tuple{xs...})
        elseif kind == 3 && m <= 3
            length(os) >= m + 1 || continue
            xs = os[end-m:end]; resize!(os, length(os) - m - 1)
            push!(os, Tuple{xs[1:m]..., Vararg{xs[end]}})
        end
    end
    (isempty(os) || !isempty(inner)) ? nothing : os[end]
end

# One side of `subopen`: `n` (from `lo` to 2), the binders' bound codes, and an open program for the
# body; the body under its binders, or `nothing`.
function open_side(bs, lo)
    isempty(bs) && return nothing
    n = Int(bs[1])
    (lo <= n <= 2 && length(bs) >= 1 + n) || return nothing
    vars = binders_of(bs[2:1+n])
    body = open_body(bs[2+n:end], vars)
    body === nothing && return nothing
    try foldr((v, x) -> UnionAll(v, x), vars; init = body) catch; nothing end
end

# `gthash` (#1652): `n` (1 or 2), the binders' bound codes, and an open program for the body (`open_body`'s
# bytes, but no `Union{}`, union or `UnitRange` leaf: any other byte is `error`); the `UnionAll`'s
# `objectid`, `jl_type_hash` and `hash`.
gt_byte(b, n) = (b < 16 && b != 9) || 32 <= b <= 36 || 48 <= b <= 51 || b == 64 || 80 <= b < 80 + n || b == 96
function gthash_of(t)
    (length(t) >= 1 && 1 <= t[1] <= 2 && length(t) >= 1 + t[1]) || return "error"
    n = Int(t[1])
    all(b -> gt_byte(b, n), t[2+n:end]) || return "error"
    u = open_side(t, 1)
    u === nothing && return "error"
    string(objectid(u), " ", ccall(:jl_type_hash, UInt, (Any,), u), " ", hash(u))
end

# `subopen` (#1385): a left side with 1 or 2 binders, 255, a right side with 0 to 2 (`open_side`); `yes`
# where `a <: b`, else `no`.
function subopen_of(t)
    bs = t
    sep = findfirst(==(0xff), bs)
    sep === nothing && return "error"
    a = open_side(bs[1:sep-1], 1)
    b = open_side(bs[sep+1:end], 0)
    (a === nothing || b === nothing) && return "error"
    a <: b ? "yes" : "no"
end

# `gnorm` (#1370): `n` (1 to 3) free `TypeVar`s, `T1`…, by bound codes (`gnorm_vars`), and a program
# over them: `open_body`'s steps, `Union` of 2 to 4 (16 + m), and `top where Tk` (111 + k). Parameters
# are normalized as Julia normalizes them when it applies a type (`normalize_unionalls`), and the result
# depends on what its type caches already hold (#1370's decision): each case runs in a fresh process
# (`gnorm_case.jl`), as the driver starts from fresh stores.
function gnorm_vars(codes)
    vars = Any[]
    for (k, code) in enumerate(codes)
        lb, ub = code == 1 ? (Union{}, Integer) : code == 2 ? (Integer, Any) : code == 3 ? (Int64, Int64) :
                 code == 4 ? (Union{}, Int64) : code == 5 ? (Union{}, Union{}) :
                 code == 6 && k > 1 ? (Union{}, vars[k-1]) : (Union{}, Any)
        push!(vars, TypeVar(Symbol("T", k), lb, ub))
    end
    vars
end

# A `gnorm` program's top, printed in hex; `error` where Julia throws or it doesn't read; `empty`. It
# takes the program's bytes, as `prog_bytes` reads them (#1657).
function gnorm_here(bs)
    (bs === nothing || isempty(bs)) && return "error"
    n = Int(bs[1])
    (1 <= n <= 3 && length(bs) >= 1 + n) || return "error"
    vars = gnorm_vars(bs[2:1+n])
    os = Any[]
    try
        for b in bs[2+n:end]
            kind, m = b ÷ 16, Int(b % 16)
            if b < 16
                push!(os, LEAVES[b + 1])
            elseif b == 66
                push!(os, UnitRange{Int64})
            elseif 80 <= b < 80 + n
                push!(os, vars[b - 79])
            elseif 112 <= b < 112 + n
                isempty(os) && continue
                push!(os, UnionAll(vars[b - 111], pop!(os)))
            elseif b == 96
                isempty(os) && continue
                push!(os, AbstractVector{pop!(os)})
            elseif b == 64
                isempty(os) && continue
                push!(os, Type{pop!(os)})
            elseif kind == 1 && 2 <= m <= 4
                length(os) >= m || continue
                xs = os[end-m+1:end]; resize!(os, length(os) - m)
                push!(os, Union{xs...})
            elseif kind == 2 && m <= 4
                length(os) >= m || continue
                xs = os[end-m+1:end]; resize!(os, length(os) - m)
                push!(os, Tuple{xs...})
            elseif kind == 3 && m <= 3
                length(os) >= m + 1 || continue
                xs = os[end-m:end]; resize!(os, length(os) - m - 1)
                push!(os, Tuple{xs[1:m]..., Vararg{xs[end]}})
            end
        end
    catch
        return "error"
    end
    isempty(os) ? "empty" : bytes2hex(codeunits(repr(os[end])))
end

# The next case's process, started while the one before runs, so that its start-up isn't waited for.
const GNORM_NEXT = Ref{Any}(nothing)

gnorm_start() = open(`$(Base.julia_cmd()) --startup-file=no $(joinpath(@__DIR__, "gnorm_case.jl"))`, "r+")

function gnorm_of(bs)
    p = GNORM_NEXT[] === nothing ? gnorm_start() : GNORM_NEXT[]
    GNORM_NEXT[] = gnorm_start()
    try
        println(p, bytes2hex(bs))
        flush(p)
        answer = readline(p)
        close(p)
        isempty(answer) ? "error" : answer
    catch
        "error"
    end
end

const BYTE_OPS = Dict(
    # Parameters normalized when applied, over free `TypeVar`s and `where` (#1370).
    "gnorm" => gnorm_of,
    # `<:` with ∀ variables on the left (#1385).
    "subopen" => subopen_of,
    # The same, on programs aimed at inner ∀s (#1518).
    "subinner" => subopen_of,
    "subarm" => subopen_of,
    # A run of binders' values guessed by `sub_env`, against Julia's static parameters (#1230).
    "subenv" => subenv_of,
    # Unions and tuples of builtins, nested, in normal form and printed.
    "normal" => normal_of,
    # Whether normalizing a normal union's components again gives it back; not always, in Julia as in
    # Verne (#588).
    "idem" => idem_of,
    # `<:` on the two types on top.
    "sub" => sub_of,
    # `typeintersect` of the two types on top (#691).
    "meet" => meet_of,
    # `Base.morespecific` on the two types on top, both ways.
    "ms" => ms_of,
    # What a call runs, over a table of signatures defined in order (#640).
    "dispatch" => dispatch_of,
    # What a call runs, over a `where` signature and others defined after it, with the static parameters (#1234).
    "wdispatch" => wdispatch_of,
    # A value's type (#652).
    "typeof" => typeof_of,
    # A value's objectid, hash and hash with a seed (#1652).
    "vhash" => vhash_of,
    # A UnionAll's objectid, jl_type_hash and hash (#1652).
    "gthash" => gthash_of,
    # The memoized flags: isconcretetype, isdispatchtuple, isbitstype.
    "flags" => flags_of,
    # The top type's objectid, jl_type_hash and hash (#1610).
    "thash" => thash_of,
    # The top type's layout: size, alignment, pointers, offsets; `none` for none (a kind's isn't modelled).
    "layout" => layout_of,
)

const OPS = Dict(k => (w -> (bs = prog_bytes(w); bs === nothing ? "error" : f(bs))) for (k, f) in BYTE_OPS)
