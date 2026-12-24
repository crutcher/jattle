# What realtypes.jl and harvest.jl count for each `<:` query (RFC 05, items 3 and 4):
#   bad          the model's answer isn't this Julia's
#   envbad       both say yes, and the environments (static parameters) differ
#   fastdef      jl_obvious_subtype has an answer; fastchanged: the model's search without it says otherwise
#   cut_X, X, X_env   for each place X where rc1 answers without finishing (gives-up.md): the queries that
#                go through it, those whose answer the alternative changes, and those where it changes only
#                the static parameters. `pointers`: equal bounds count as one object; `meet_opaque`:
#                substitution enters an `Intersect` (bug 915's fix); `closed_search`: set inclusion instead
#   X_gaveup     the alternative needs more than ALT_BUDGET search steps
#   proposed...  the spec that RFC 05 proposes (every switch of PROPOSED off): answers and environments that differ
#                from rc1's, those of them where a parameter's value differs (and not only the range of an undefined
#                one), queries it refuses (counted in `proposed` too), and those it gives up on after FULL_BUDGET steps. `proposed_differs`: answers that differ
#                from this Julia's (the same as `proposed` on rc1, but not on a patched build)
#   steps1k ...  queries that take the model more than that many steps
include(joinpath(@__DIR__, "envtest.jl"))

mutable struct Count
    n::Dict{Symbol,Int}
    order::Vector{Symbol}
    examples::Dict{Symbol,Vector{String}}
end
# The places of gives-up.md: `cut_X` counts the queries that go through place X, `X` those whose answer changes
# with the alternative (`X_env`: only their static parameters do).
const PLACES = [:left_numbers, :tuple_reps, :lb_shortcut, :exit_unchecked, :declared_unchecked, :gt_shortcut, :diag_scope, :type_leaf, :any_length, :offset_vars,
                :meet_widened, :limit_slow, :env_prune, :flag_leaks, :kind_cap, :split_inner, :outer_taint, :pointers, :meet_opaque, :closed_search,
                :whole_vararg]
const KEYS = [:pairs, :skipped, :true_, :bad, :envs, :envbad, :slots, :undefined, :spchecked, :spbad, :fastdef, :fastchanged,
              :steps1k, :steps10k, :steps100k, :maxsteps, :proposed, :proposed_env, :proposed_value, :proposed_differs, :proposed_refused, :proposed_gaveup, :proposed_maxsteps, :proposed_steps1k, :proposed_steps10k,
              :proposed_steps100k, (Symbol(:cut_, k) for k in PLACES)..., PLACES...,
              (Symbol(k, :_env) for k in PLACES)..., (Symbol(k, :_gaveup) for k in PLACES)...]
const FULL_BUDGET = 1_000_000   # for the proposed spec: model.jl with every switch of PROPOSED off
const ALT_BUDGET = 20_000       # search steps for an alternative: without its cuts a search can run away
# The answer and environment with the alternative of place `k`: true, false, :gave_up past ALT_BUDGET steps,
# or :refused. (No closures over `x` and `y`: 1.14 would compile one per pair.)
function alternative(x, y, k; env = false)
    FEATURES[k] = false
    r, e = try
        env ? verdict_env(x, y; budget = ALT_BUDGET) : (verdict(x, y; budget = ALT_BUDGET), nothing)
    catch err
        err isa Unsupported ? :refused : Symbol("crash:", typeof(err)), nothing
    end
    FEATURES[k] = true
    (r === :yes ? true : r === :no ? false : r), e
end
Count() = Count(Dict(k => 0 for k in KEYS), KEYS, Dict{Symbol,Vector{String}}())
hit!(c, k, by = 1) = (c.n[k] += by; nothing)
function example!(c, k, s)
    v = get!(c.examples, k, String[])
    length(v) < 8 && push!(v, s)
    nothing
end
short(x) = (s = string(x); length(s) > 700 ? string(first(s, 700), " …") : s)

nunions(t) = t isa Union ? 1 + nunions(t.a) + nunions(t.b) : t isa UnionAll ? nunions(t.var.ub) + nunions(t.body) :
    t isa DataType && t.name === Tuple.name ? sum(p -> nunions(Base.isvarargtype(p) ? Base.unwrapva(p) : p), t.parameters; init = 0) : 0
function obvious(x, y)
    r = Ref{Cint}(2)
    ccall(:jl_obvious_subtype, Cint, (Any, Any, Ptr{Cint}), x, y, r) == 0 ? nothing : r[] == 1
end

function check!(c, x, y)
    hit!(c, :pairs)
    j = julia_sub(x, y)
    m = model_sub(x, y)
    if !(j isa Bool && m isa Bool)
        hit!(c, :skipped)
        example!(c, :skipped, "$(short(x))  <:  $(short(y))   julia=$j model=$m")
        return
    end
    n = STEPS[]
    went = copy(CUTS)
    c.n[:maxsteps] = max(c.n[:maxsteps], n)
    n > 1_000 && hit!(c, :steps1k)
    n > 10_000 && hit!(c, :steps10k)
    n > 100_000 && (hit!(c, :steps100k); example!(c, :steps100k, "$n steps: $(short(x))  <:  $(short(y))"))
    j && hit!(c, :true_)
    if j != m
        hit!(c, :bad)
        example!(c, :bad, "$(short(x))  <:  $(short(y))   julia=$j model=$m")
    end
    if obvious(x, y) !== nothing
        hit!(c, :fastdef)
        FEATURES[:obvious_subtype] = false
        full = model_sub(x, y)
        FEATURES[:obvious_subtype] = true
        if full !== m
            hit!(c, :fastchanged)
            example!(c, :fastchanged, "$(short(x))  <:  $(short(y))   julia=$j")
        end
    end
    nunions(x) > 1 && push!(went, :left_numbers)
    y !== Any && SubModel.var_free(x) && SubModel.var_free(y) && push!(went, :closed_search)
    for k in went
        hit!(c, Symbol(:cut_, k))
    end
    env = m && y isa UnionAll ? msub_env(x, y)[2] : nothing
    # the alternative of each place; one that only matters where the search went is tried only there
    for k in PLACES
        k in went || continue
        r = alternative(x, y, k)[1]
        if r === :gave_up
            hit!(c, Symbol(k, :_gaveup))
            example!(c, Symbol(k, :_gaveup), "$(short(x))  <:  $(short(y))")
        elseif r !== m
            hit!(c, k)
            example!(c, k, "$(short(x))  <:  $(short(y))   julia=$j without=$r")
        elseif env !== nothing && k !== :closed_search
            r, e2 = alternative(x, y, k; env = true)
            if r === true && !same_env(env, e2)
                hit!(c, Symbol(k, :_env))
                example!(c, Symbol(k, :_env), "$(short(x))  <:  $(short(y))")
            end
        end
    end
    foreach(k -> FEATURES[k] = false, PROPOSED)
    r = try verdict(x, y; budget = FULL_BUDGET) catch err; err isa Unsupported ? :refused : Symbol("crash:", typeof(err)) end
    n = STEPS[]
    e2 = r === :yes && env !== nothing ? verdict_env(x, y; budget = FULL_BUDGET)[2] : nothing
    foreach(k -> FEATURES[k] = true, PROPOSED)
    c.n[:proposed_maxsteps] = max(c.n[:proposed_maxsteps], n)
    r === :refused && hit!(c, :proposed_refused)
    n > 1_000 && hit!(c, :proposed_steps1k)
    n > 10_000 && hit!(c, :proposed_steps10k)
    n > 100_000 && (hit!(c, :proposed_steps100k); example!(c, :proposed_steps100k, "$n steps: $(short(x))  <:  $(short(y))"))
    if r !== (j ? :yes : :no)
        hit!(c, :proposed_differs)
        example!(c, :proposed_differs, "$(short(x))  <:  $(short(y))   julia=$j proposed=$r")
    end
    if r === :gave_up
        hit!(c, :proposed_gaveup)
        example!(c, :proposed_gaveup, "$(short(x))  <:  $(short(y))")
    elseif r !== (m ? :yes : :no)
        hit!(c, :proposed)
        example!(c, :proposed, "$(short(x))  <:  $(short(y))   julia=$j proposed=$r")
    elseif e2 !== nothing && !same_env(env, e2)
        hit!(c, :proposed_env)
        if any(((p, q),) -> (a = defined_value(p); b = defined_value(q); (a === nothing) != (b === nothing) || a !== nothing && something(a) !== something(b)), zip(env, e2))
            hit!(c, :proposed_value)
            example!(c, :proposed_value, "$(short(x))  <:  $(short(y))\n      julia=$(showenv(env))\n      proposed=$(showenv(e2))")
        end
        example!(c, :proposed_env, "$(short(x))  <:  $(short(y))\n      julia=$(showenv(env))\n      proposed=$(showenv(e2))")
    end
    if j && m && y isa UnionAll
        je, me = julia_env(x, y)[2], msub_env(x, y)[2]
        hit!(c, :envs)
        hit!(c, :slots, length(je))
        hit!(c, :undefined, count(s -> defined_value(s) === nothing, je))
        if !same_env(je, me)
            hit!(c, :envbad)
            example!(c, :envbad, "$(short(x))  <:  $(short(y))\n      julia=$(showenv(je))\n      model=$(showenv(me))")
        end
    end
    nothing
end
function report(name, c)
    println("RESULT ", name, " ", join((string(k, " ", c.n[k]) for k in KEYS), " "))
    for key in KEYS, s in get(c.examples, key, String[])
        println("  ", key, ": ", s)
    end
end
if abspath(PROGRAM_FILE) == @__FILE__      # measure.jl <universe> [shard/nshards]: one pair in ten of a random universe
    k, n = length(ARGS) > 1 ? parse.(Int, split(ARGS[2], '/')) : (1, 1)
    U = universe(ARGS[1])
    c = Count()
    for i in k:n:length(U), j in 1+mod(i, 10):10:length(U)
        check!(c, U[i], U[j])
    end
    report("places:" * ARGS[1], c)
end
