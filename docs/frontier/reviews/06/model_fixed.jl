# A corrected stage 1 fragment, written AFTER the first reference run, to find what the fragment
# must contain to be exact on this corpus. It is fitted to the corpus: its zero differences are not
# evidence that it is exact elsewhere. Its use is to name the missing pieces:
#
# 1. Constants (Julia's `Const`). Literals are constants; builtins fold on constants; `isa` on a
#    concrete type is decided; a constant condition takes one branch; calls with constant arguments
#    are analysed with them (`ipo_constant_propagation`).
# 2. Narrowing (Julia's `Conditional`): `v isa T ? a : b` narrows `v` in each branch.
# 3. Joins are unions (tmerge forms the union of concrete types, `typelimits.jl` `tmerge`);
#    `promote_typejoin_union` is applied once, only where Base applies it (`@default_eltype`,
#    broadcast). `promote_op` sites take the raw union.
# 4. Union splitting: a call with union-typed arguments is split when `unionsplitcost` (the product of
#    the union lengths, leaving out the largest) is at most 4.
# 5. `max_methods = 3` over a table that is known exactly: a call with an abstract argument to a USER
#    function counts the methods that may apply; more than 3 gives `Any`. For Base operations, an
#    abstract row must be recorded from the reference as data (here: `+` with an `Any` argument).
# 6. The element passes through `iterate(::Generator)`'s tuple: a `Type{T}` element widens to
#    `typeof(T)` (`DataType`).
# 7. No applicable method gives `Union{}`.
#
# Still refused: recursion, a loop whose carried type changes, Base internals (`accumulate`'s helpers,
# `view`), a union too complex for tmerge to keep.

struct K; v::Any; end                         # a constant

widen(a) = a isa K ? (a.v isa Type ? Type{a.v} : typeof(a.v)) : a
isrefuse(a) = a === REFUSE

# The type a value of `a` has as a tuple element (`tuple_tfunc`): `Type{T}` becomes `typeof(T)`.
function tparam(a)
    t = widen(a)
    Base.isType(t) && return typeof(t.parameters[1])
    t
end

function fjoin(a, b)
    (isrefuse(a) || isrefuse(b)) && return REFUSE
    a === Union{} && return b
    b === Union{} && return a
    a isa K && b isa K && isequal(a.v, b.v) && return a
    u = Union{widen(a), widen(b)}
    # tmerge keeps a union of concrete types; past three members it widens members that share a
    # type name (two tuples, say). Don't model that: refuse.
    ms = Base.uniontypes(u)
    if length(ms) > 3
        names = [Base.unwrap_unionall(m).name for m in ms if Base.unwrap_unionall(m) isa DataType]
        length(unique(names)) < length(names) && return REFUSE
    end
    u
end

members(a) = (t = widen(a); t isa Union ? Any[Base.uniontypes(t)...] : Any[a])
isunion(a) = widen(a) isa Union

function splitcost(args)
    nu = 1; mx = 2
    for a in args
        isunion(a) || continue
        n = length(Base.uniontypes(widen(a)))
        if n > mx; mx, n = n, mx; end
        nu *= n
    end
    nu
end

# Each combination of union members, or `nothing` if the cost is over 4.
function splits(args)
    any(isunion, args) || return [args]
    splitcost(args) <= 4 || return nothing
    combos = [Any[]]
    for a in args
        combos = [vcat(c, Any[m]) for c in combos for m in members(a)]
    end
    combos
end

struct FEnv
    case::Case
    params::Vector{Any}
    v::Any
    y::Any
    stack::Vector{Symbol}
end
FEnv(c::Case) = FEnv(c, Any[], nothing, nothing, Symbol[])
with(env::FEnv; params = env.params, v = env.v, y = env.y, stack = env.stack) =
    FEnv(env.case, params, v, y, stack)

# Abstract rows recorded from the reference (`Base.promote_op` on 1.14.0-rc1), as data.
const ABSTRACT_ROWS = Dict{Tuple{Symbol,Vector{Any}},Any}(
    (:+, Any[Any, Int64]) => Any,
    (:+, Any[Int64, Any]) => Any,
)

fty(::X, env::FEnv) = env.case.eltype
fty(p::P, env::FEnv) = env.params[p.i]
fty(::V, env::FEnv) = env.v
fty(::Y, env::FEnv) = env.y
fty(l::Lit, env::FEnv) = K(l.v)
fty(t::TypeLit, env::FEnv) = K(t.t)
fty(::Err, env::FEnv) = Union{}
function fty(g::G, env::FEnv)
    d = only(filter(x -> x.name === g.name, env.case.globals))
    d.isconst ? K(eval(Meta.parse(d.value))) : Any
end
function fty(a::AnyOf, env::FEnv)
    t = fty(a.e, env)
    isrefuse(t) ? REFUSE : t === Union{} ? Union{} : Any
end

function op1(f::Symbol, args::Vector{Any})
    any(a -> a === Union{}, args) && return Union{}
    if f === :isa
        t = widen(args[1]); T = (args[2]::K).v
        isconcretetype(t) && return K(t <: T)
        typeintersect(t, T) === Union{} && return K(false)
        t <: T && return K(true)
        return Bool
    end
    if f === :typeof
        t = widen(args[1])
        return isconcretetype(t) ? K(t) : REFUSE
    end
    if f === :ifelse
        c = args[1]
        c isa K && return c.v ? args[2] : args[3]
        widen(c) === Bool || return REFUSE
        return fjoin(args[2], args[3])
    end
    fn = get(OPS, f, nothing)
    fn === nothing && return REFUSE
    if all(a -> a isa K, args)
        try
            return K(fn(map(a -> a.v, args)...))
        catch
            return REFUSE
        end
    end
    ts = Any[widen(a) for a in args]
    if all(isconc, ts)
        try
            return typeof(fn(map(sample, ts)...))
        catch
            return REFUSE
        end
    end
    get(ABSTRACT_ROWS, (f, ts), REFUSE)
end

function fty(o::Op, env::FEnv)
    args = Any[fty(a, env) for a in o.args]
    any(isrefuse, args) && return REFUSE
    any(a -> a === Union{}, args) && return Union{}
    ss = splits(args)
    ss === nothing && return REFUSE
    reduce(fjoin, (op1(o.f, s) for s in ss); init = Union{})
end

# Narrow the variable a condition tests, for one branch.
function narrowed(c::E, env::FEnv, yes::Bool)
    c isa Op && c.f === :isa && c.args[2] isa TypeLit || return env
    T = c.args[2].t
    var = c.args[1]
    nar(t) = (w = widen(t); yes ? typeintersect(w, T) : Base.typesplit(w, T))
    var isa V && return with(env; v = nar(env.v))
    if var isa P
        ps = copy(env.params); ps[var.i] = nar(ps[var.i])
        return with(env; params = ps)
    end
    env
end

function fty(i::If, env::FEnv)
    c = fty(i.c, env)
    isrefuse(c) && return REFUSE
    c === Union{} && return Union{}
    c isa K && return c.v === true ? fty(i.a, env) : c.v === false ? fty(i.b, env) : Union{}
    widen(c) === Bool || return REFUSE
    fjoin(fty(i.a, narrowed(i.c, env, true)), fty(i.b, narrowed(i.c, env, false)))
end

function fty(t::Tup, env::FEnv)
    args = Any[fty(a, env) for a in t.args]
    any(isrefuse, args) && return REFUSE
    any(a -> a === Union{}, args) && return Union{}
    all(a -> a isa K, args) && return K(Tuple(a.v for a in args))
    Tuple{map(tparam, args)...}
end

function fty(l::Loop, env::FEnv)
    t0 = fty(l.init, env)
    isrefuse(t0) && return REFUSE
    t1 = fty(l.step, with(env; y = t0))
    isrefuse(t1) && return REFUSE
    widen(t1) === widen(t0) ? widen(t0) : REFUSE
end

function fty(l::Let, env::FEnv)
    t = fty(l.e, env)
    isrefuse(t) ? REFUSE : fty(l.body, with(env; v = t))
end

function call1(f::UFun, args::Vector{Any}, env::FEnv)
    ts = Any[widen(a) for a in args]
    fits(m) = length(m.sig) == length(ts)
    if all(isconc, ts)
        app = filter(m -> fits(m) && all(ts .<: m.sig), f.methods)
        isempty(app) && return Union{}                          # MethodError
        # most specific: a typed signature beats an untyped one
        m = length(app) == 1 ? only(app) : only(filter(m -> !all(==(Any), m.sig), app))
        return fty(m.body, with(env; params = args, stack = vcat(env.stack, f.name)))
    end
    # abstract arguments: the methods that may apply, in the user's table (known exactly)
    app = filter(m -> fits(m) && all(typeintersect.(ts, m.sig) .!== Union{}), f.methods)
    length(app) > 3 && return Any                               # max_methods
    isempty(app) && return Union{}
    reduce(fjoin, (fty(m.body, with(env; params = Any[typeintersect(t, s) for (t, s) in zip(ts, m.sig)],
                                     stack = vcat(env.stack, f.name))) for m in app); init = Union{})
end

function fty(c::Call, env::FEnv)
    c.fn in env.stack && return REFUSE                          # recursion
    args = Any[fty(a, env) for a in c.args]
    any(isrefuse, args) && return REFUSE
    any(a -> a === Union{}, args) && return Union{}
    f = only(filter(u -> u.name === c.fn, env.case.funs))
    ss = splits(args)
    ss === nothing && return call1(f, Any[widen(a) for a in args], env)   # no split: as abstract
    reduce(fjoin, (call1(f, s, env) for s in ss); init = Union{})
end

function stage1_fixed(c::Case)
    c.kind === :control && return :control
    c.form === :raw && return get(RAW_ANSWERS_FIXED, c.id, REFUSE)
    c.form === :maptype && return Base.promote_typejoin_union(c.body.t)
    env = FEnv(c)
    if c.pred !== nothing
        p = fty(c.pred, env)
        isrefuse(p) && return REFUSE
        p === Union{} && return Union{}
        p isa K && p.v === false && return Union{}
        widen(p) === Bool || return REFUSE
    end
    c.eltype === Union{} && return Union{}
    t = fty(c.body, env)
    isrefuse(t) && return REFUSE
    c.form === :findall && return widen(t) === Bool ? Int64 : REFUSE
    Base.promote_typejoin_union(tparam(t))
end

const RAW_ANSWERS_FIXED = Dict{String,Any}(
    # The user's table: 3 methods may apply, each returns Int64; then 4: Any.
    "B-fourth-method-flip" => "Int64[]\nAny[]",
    # @max_methods 1 in Main: 2 methods may apply > 1: Any. (Needs the per-module setting as input.)
    "B-max-methods-1" => "Any[]",
    # Cost 2*2 = 4: split, every case one method returning 1. Cost 2*3 = 6: not split; 4 methods
    # may apply > 3: Any.
    "B-union-split-two-args-cost-4" => "Int64[]",
    "B-union-split-two-args-cost-6" => "Any[]",
    "C-bcast-plus-float" => "Float64[]",
    # Default mode only: the compiled broadcast gives `DataType`, the interpreter (`--compile=min`)
    # `Core.TypeEgal{Int64}`. Measured, not derived: the fragment would have to pin the mode.
    "C-bcast-typeof" => "DataType[]",
    "C-product" => "Matrix{Float64}(undef, 0, 0)",
    "C-flatten" => "Int64[]",
    "C-dict" => "Dict{Int64, Float64}()",
    "C-zip-destructure" => "Tuple{Int64, Float64}[]",
    # Base internals with loops: still refused.
    "D-accumulate-branch" => REFUSE,
    "D-cumsum-any" => REFUSE,
    "D-cumsum-real" => REFUSE,
    "D-cumsum-int8" => REFUSE,
    "D-cumprod-int" => REFUSE,
    "D-accumulate-real" => REFUSE,
    # promote_op takes the raw union.
    "D-findmax-dims-empty" => "Matrix{Union{Float64, Int64}}(undef, 1, 0)",
    "D-eachslice-eltype" => REFUSE,
    "D-promote-op-direct" => "Union{Float64, Int64}",
    # World = the caller's world: the frame's world has 3 methods, the latest 4.
    "E-world-old-vs-new" => "Int64[]\nAny[]",
)
