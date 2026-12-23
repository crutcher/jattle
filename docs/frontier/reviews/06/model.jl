# RFC 06's stage 1 rules, as a small model over the expression language of `cases.jl`.
#
# Written from the RFC's text before the reference was run (see the commit history), read as
# charitably as it allows:
#
# - The answer is `infer(f, (eltype,))`. Where Base applies `promote_typejoin_union` to it
#   (`@default_eltype`, `array.jl:829`; broadcast, `broadcast.jl:760`), the model does too, once,
#   at the end. Where Base takes the raw answer (`promote_op` sites), it doesn't.
# - "Builtins on concrete types, as data": every operation in `Op` (Verne's builtins table has
#   `+ - * / == >`, `typeof`, `isa`, `tuple`, `getindex`, the number constructors; `ifelse` is a Core
#   builtin) on concrete argument types has a row. The row's result type is taken from the reference
#   by running the operation on a sample value of each argument type: these methods are type-stable,
#   so that is the type Julia infers. `typeof(::T)` gives `Type{T}`, `error()` gives `Union{}`,
#   `Any[e][1]` gives `Any`. A type table has no constants, so `isa` gives `Bool`.
# - "Straight-line methods where each call has one applicable method": a user call with concrete
#   argument types and exactly one applicable method is analysed through its body.
# - "Branches joined by `promote_typejoin_union`": `c ? a : b` is `promote_typejoin_union(Union{A,B})`.
# - Refused (`nothing`): a non-concrete argument to an operation or a call ("`Any`-typed
#   arguments"; a branch join that is abstract counts, since the rules cover concrete types only),
#   recursion, a loop whose carried type changes, zero or several applicable methods, anything else
#   the rules don't name. `Union{}` arguments make the result `Union{}` (the code is unreachable).
# - Iterators, which the RFC doesn't mention: the body sees `x::eltype(input)`; a filter's predicate
#   must be `Bool` (`Union{}` makes the result `Union{}`). `f isa Type` gives `f` (`array.jl:824`),
#   then `promote_typejoin_union`.

include("cases.jl")

const REFUSE = nothing

isconc(T) = T === Union{} || isconcretetype(T) || (T isa Type && Base.isType(T))

sample(::Type{Int64}) = 1
sample(::Type{Float64}) = 1.5
sample(::Type{Bool}) = true
sample(::Type{Nothing}) = nothing
sample(::Type{String}) = "s"
sample(::Type{T}) where {T<:Integer} = T(1)
sample(T) = error("no sample for $T")

const OPS = Dict{Symbol,Any}(:+ => +, :- => -, :* => *, :/ => /, :> => >, :(==) => ==,
    :neg => -, :Int8 => Int8, :Int16 => Int16, :Int32 => Int32, :Int64 => Int64, :UInt8 => UInt8)

struct Env
    case::Case
    params::Vector{Any}      # types of a1, a2, ...
    v::Any                   # type of `v`
    y::Any                   # type of `y`
    stack::Vector{Symbol}    # user functions being analysed
end
Env(c::Case) = Env(c, Any[], nothing, nothing, Symbol[])

join_lit(a, b) = Base.promote_typejoin_union(Union{a, b})

# Each rule returns a type or REFUSE.
ty(::X, env::Env) = env.case.eltype
ty(p::P, env::Env) = env.params[p.i]
ty(::V, env::Env) = env.v
ty(::Y, env::Env) = env.y
ty(l::Lit, env::Env) = typeof(l.v)
ty(t::TypeLit, env::Env) = Type{t.t}
ty(::Err, env::Env) = Union{}
function ty(g::G, env::Env)
    d = only(filter(x -> x.name === g.name, env.case.globals))
    d.isconst ? typeof(eval(Meta.parse(d.value))) : Any
end
function ty(a::AnyOf, env::Env)
    t = ty(a.e, env)
    t === REFUSE && return REFUSE
    t === Union{} ? Union{} : Any
end

function ty(o::Op, env::Env)
    ts = Any[ty(a, env) for a in o.args]
    any(t -> t === REFUSE, ts) && return REFUSE
    any(t -> t === Union{}, ts) && return Union{}
    if o.f === :isa
        return isconc(ts[1]) ? Bool : REFUSE
    end
    all(isconc, ts) || return REFUSE
    o.f === :typeof && return Type{ts[1]}
    o.f === :ifelse && return ts[1] === Bool ? Union{ts[2], ts[3]} : REFUSE
    f = get(OPS, o.f, nothing)
    f === nothing && return REFUSE
    try
        return typeof(f(map(sample, ts)...))
    catch
        return REFUSE
    end
end

function ty(i::If, env::Env)
    c = ty(i.c, env)
    c === REFUSE && return REFUSE
    c === Union{} && return Union{}
    c === Bool || return REFUSE
    a = ty(i.a, env); b = ty(i.b, env)
    (a === REFUSE || b === REFUSE) && return REFUSE
    join_lit(a, b)
end

function ty(t::Tup, env::Env)
    ts = Any[ty(a, env) for a in t.args]
    any(x -> x === REFUSE, ts) && return REFUSE
    any(x -> x === Union{}, ts) && return Union{}
    Tuple{ts...}
end

function ty(l::Loop, env::Env)
    t0 = ty(l.init, env)
    t0 === REFUSE && return REFUSE
    t1 = ty(l.step, Env(env.case, env.params, env.v, t0, env.stack))
    t1 === t0 ? t0 : REFUSE
end

function ty(l::Let, env::Env)
    t = ty(l.e, env)
    t === REFUSE && return REFUSE
    ty(l.body, Env(env.case, env.params, t, env.y, env.stack))
end

function ty(c::Call, env::Env)
    c.fn in env.stack && return REFUSE                  # recursion
    ts = Any[ty(a, env) for a in c.args]
    any(t -> t === REFUSE, ts) && return REFUSE
    any(t -> t === Union{}, ts) && return Union{}
    all(isconc, ts) || return REFUSE                    # "Any-typed arguments"
    f = only(filter(u -> u.name === c.fn, env.case.funs))
    app = filter(m -> length(m.sig) == length(ts) && all(ts .<: m.sig), f.methods)
    length(app) == 1 || return REFUSE                   # one applicable method
    ty(only(app).body, Env(env.case, ts, nothing, nothing, vcat(env.stack, c.fn)))
end

# The stage 1 answer for a case: a type, REFUSE, or :control (no inference reaches the output).
function stage1(c::Case)
    c.kind === :control && return :control
    c.form === :raw && return get(RAW_ANSWERS, c.id, REFUSE)
    if c.form === :maptype
        return Base.promote_typejoin_union(c.body.t)   # `f isa Type`, then line 829
    end
    env = Env(c)
    if c.pred !== nothing
        p = ty(c.pred, env)
        p === REFUSE && return REFUSE
        p === Union{} && return Union{}
        p === Bool || return REFUSE
    end
    c.eltype === Union{} && return Union{}              # nothing to iterate
    t = ty(c.body, env)
    t === REFUSE && return REFUSE
    # `findall`: the body is the predicate; the result's elements are `keys(A)` of a Vector.
    c.form === :findall && return t === Bool ? Int64 : REFUSE
    Base.promote_typejoin_union(t)
end

# Raw programs, answered by hand under the same rules. Each value is the predicted output (a String)
# or REFUSE.
const RAW_ANSWERS = Dict{String,Any}(
    # `h` calls `f` with an `Any` argument: refused, in both statements.
    "B-fourth-method-flip" => REFUSE,
    "B-max-methods-1" => REFUSE,
    # Added after the first run, answered by the same rules: the arguments are branch joins, which
    # are abstract (`Signed`, `Real`): refused.
    "B-union-split-two-args-cost-4" => REFUSE,
    "B-union-split-two-args-cost-6" => REFUSE,
    # `+(::Int64, ::Float64)` is a concrete row.
    "C-bcast-plus-float" => "Float64[]",
    # Added after the first run: `typeof(::Int64)` is the row `Type{Int64}`; broadcast applies
    # `promote_typejoin_union`, which keeps it.
    "C-bcast-typeof" => "Type{Int64}[]",
    # Product: the body sees `x::Int64, y::Float64`; `+` gives `Float64`; a 0×0 matrix.
    "C-product" => "Matrix{Float64}(undef, 0, 0)",
    # Flatten: the inner iterator `1:x` has eltype `Int64`.
    "C-flatten" => "Int64[]",
    # Pairs `Int64 => Float64`.
    "C-dict" => "Dict{Int64, Float64}()",
    # Destructuring a `Tuple{Int64, Float64}` with `indexed_iterate`, a concrete row each.
    "C-zip-destructure" => "Tuple{Int64, Float64}[]",
    # `promote_op` sites. `accumulate`'s helpers loop over `v` and call `iterate`, `first` and
    # `reduce_first`, Base functions whose tables differ from Julia's: refused.
    "D-accumulate-branch" => REFUSE,
    "D-cumsum-any" => REFUSE,
    "D-cumsum-real" => REFUSE,
    "D-cumsum-int8" => REFUSE,
    "D-cumprod-int" => REFUSE,
    "D-accumulate-real" => REFUSE,
    # `promote_op(f, Int64)` with `f = x -> x > 2 ? 1 : 2.0`: the branch join gives `Real`, and the
    # site adds nothing; Base prints the empty result matrix with its element type. (The case first
    # used a non-empty matrix, which never reaches `promote_op`; replaced after the first run.)
    "D-findmax-dims-empty" => "Matrix{Real}(undef, 1, 0)",
    # `promote_op(view, Matrix{Int64}, Int64, Colon)`: `view` is Base code: refused.
    "D-eachslice-eltype" => REFUSE,
    "D-promote-op-direct" => "Real",
    # Any-typed argument in both worlds.
    "E-world-old-vs-new" => REFUSE,
)

# The predicted printed output of a non-raw case from its stage 1 type.
function predicted_output(c::Case, t)
    t === REFUSE && return REFUSE
    t === :control && return :control
    t isa String && return t
    if c.form === :set
        return sprint(print, Set{t}())
    end
    sprint(print, Vector{t}())
end
