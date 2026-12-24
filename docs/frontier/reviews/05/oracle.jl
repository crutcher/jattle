# A sketch of an oracle for `<:` with variables on the right (RFC 05), and what it would have found.
#   julia +1.14.0-rc1 --startup-file=no oracle.jl <universe> [shard/nshards] [fixed]
#   ... oracle.jl cases            which of the held-out wrong answers (heldout/cases.jl) it notices
#   ... oracle.jl calls [k/n]      each compiled call of rc1's own code against its method: is the yes certified?
#   ... oracle.jl certificates [k/n]   the same calls, the certificate alone, concrete argument types apart
# With `fixed` it judges the spec that RFC 05 proposes (every switch of PROPOSED off), instead of this Julia.
# The left side is closed: a universe type whose own variables are replaced by random types within their
# bounds. The oracle never follows the search. It says what the answer means on closed types:
#   certificate   a yes comes with an environment. Its values must satisfy the declared bounds, and the
#                 left must be below the right with the values put in, both closed queries (`included`).
#                 A left side with unions is split first, since each member may need its own values.
#   witness       without a certificate, or for a no: search a pool of closed types (the parts of both
#                 sides, and unions of two; for a length, 0 to 4) for values that satisfy the same check.
#   samples       a yes with neither may need another witness for each value (`Ref`, `Integer`, a Vararg):
#                 draw the types of a few values of the left side, and look for a witness for each.
# A yes that fails the last is suspect (the pool may be too small); a no with a witness is wrong for certain.
# (Two sides without variables need none of this: `included` decides them.)
# When a variable's uses are inside a union, a nested `where` or a Vararg, whether the diagonal rule holds for it
# depends on the search: a finding that turns on that is `unclear`, not a finding.
# Every yes is judged, and one no in NO_SAMPLE of those that aren't obvious.
# Each finding is then put down to the first switch of model.jl that turns the answer round.
isdefined(@__MODULE__, :SubModel) || include(joinpath(@__DIR__, "envtest.jl"))
using Random
@nospecialize                   # types are data here: compile each function once, not once for each type
const Inc = SubModel
const STEP_BUDGET = 20_000      # an alternative without its cuts can run away
const NO_SAMPLE = 10
bounded(x, y) = (r = try verdict(x, y; budget = STEP_BUDGET) catch err; err isa Inc.Unsupported ? :refused : :crash end;
    r === :yes ? true : r === :no ? false : r)

# A closed query. With a `where` inside, `included` has no answer: this Julia's yes is taken if the complete search
# (every switch of PROPOSED off) says yes too. `ASKED` counts them.
const ASKED = Ref(0)
closed_le(x, y) = x === Union{} || y === Any || x === y ||
    (Inc.var_free(x) && Inc.var_free(y) ? Inc.included(x, y) : (ASKED[] += 1; x <: y && complete(x, y)))
function complete(x, y)
    old = Bool[FEATURES[k] for k in PROPOSED]
    foreach(k -> FEATURES[k] = false, PROPOSED)
    r = bounded(x, y)
    foreach((k, o) -> FEATURES[k] = o, PROPOSED, old)
    r === true
end
function put(t, vs, ws)         # the variables `vs` replaced by `ws`
    for (v, w) in zip(vs, ws); t = Inc.subst(w === Union{} ? drop_empty(t, v) : t, v, w); end
    t
end
# A tuple with an element of type Union{} has no values. Julia refuses to build it, so `v`'s are taken out first.
function drop_empty(t, v)
    t === v && return Union{}
    t isa Union && return Union{drop_empty(t.a, v), drop_empty(t.b, v)}
    Inc.is_tuple_type(t) || return t
    ps = Any[Inc.is_vararg(p) ? p : drop_empty(p, v) for p in t.parameters]
    any(p -> p === Union{}, ps) ? Union{} : Tuple{ps...}
end
function open_vars(y)
    vs = TypeVar[]
    while y isa UnionAll; push!(vs, y.var); y = y.body; end
    vs, y
end
# How often `v` is an ordinary element of `t`; -1 when a union, a nested `where` or a Vararg makes the count depend on more.
function plain_uses(t, v, inside = false)
    t === v && return inside ? -1 : 1
    t isa Union && return (a = plain_uses(t.a, v, true); b = plain_uses(t.b, v, true); a == 0 && b == 0 ? 0 : -1)
    t isa UnionAll && return Inc.has_var(t, v) ? -1 : 0
    if Inc.is_tuple_type(t)
        n = 0
        for p in t.parameters
            k = Inc.is_vararg(p) ? (plain_uses(Inc.va_T(p), v, inside) == 0 ? 0 : -1) : plain_uses(p, v, inside)
            k < 0 && return -1
            n += k
        end
        return n
    end
    0
end
can_be_diagonal(body, v) = !Inc.occurs_inv(body, v) && Inc.is_leaf_typevar(v)
# Is `v` diagonal, if every use that depends on the search counts (strict), and if none does?
diagonal(body, v, strict) = can_be_diagonal(body, v) && (n = plain_uses(body, v); n < 0 ? strict : n > 1)
is_length(t, v) = t isa Union ? is_length(t.a, v) || is_length(t.b, v) : t isa UnionAll ? is_length(t.body, v) :
    Inc.is_vararg(t) ? Inc.va_N(t) === v || is_length(Inc.va_T(t), v) : Inc.is_some_Type(t) ? is_length(Inc.tparam(t), v) :
    t isa DataType && any(p -> is_length(p, v), t.parameters)

is_open(t) = t isa TypeVar || t isa Type && Base.has_free_typevars(t)
holds_value(lb, ub) = lb === Union{} && ub === Any       # only then can a variable be a value, such as the 1 of Val{1}
# `quick`: let this Julia's `<:` rule values out first. It is a hundred times faster, and wrong noes only lose a witness.
function holds(x, vs, body, ws, diag; quick = false, checked = false)
    for (i, v) in enumerate(vs)
        w = ws[i]
        w isa Type || (holds_value(put(v.lb, vs, ws), put(v.ub, vs, ws)) || return false; continue)
        diag[i] && !(isconcretetype(w) || w === Union{}) && return false
        checked && !is_open(v.lb) && !is_open(v.ub) && continue
        closed_le(put(v.lb, vs, ws), w) && closed_le(w, put(v.ub, vs, ws)) || return false
    end
    t = put(body, vs, ws)
    (!quick || x <: t) && closed_le(x, t)
end
parts!(out, t) = (t isa Type && !Base.has_free_typevars(t) && push!(out, t);
    t isa Union ? (parts!(out, t.a); parts!(out, t.b)) :
    t isa UnionAll ? (parts!(out, t.var.lb); parts!(out, t.var.ub); parts!(out, t.body); opened!(out, t)) :
    t isa DataType ? foreach(p -> parts!(out, Inc.is_vararg(p) ? Inc.va_T(p) : p), t.parameters) :
    Inc.is_some_Type(t) ? parts!(out, Inc.tparam(t)) : t isa Int ? push!(out, t) : nothing; out)

# The members of the unions of `x`, those inside tuples too; a Vararg stays whole, and so does `x` past 64 of them.
function members(x)
    x isa Union && return Any[members(x.a); members(x.b)]
    Inc.is_tuple_type(x) || return Any[x]
    lists = Any[Any[]]
    for p in x.parameters
        ms = Inc.is_vararg(p) ? Any[p] : members(p)
        length(lists) * length(ms) > 64 && return Any[x]
        lists = Any[Any[l; Any[m]] for l in lists for m in ms]
    end
    Any[Tuple{l...} for l in lists]
end

# What a variable can stand for in place of a `where`: its body at either bound, and its parts under the `where`.
function opened!(out, t)
    keep(f) = (r = try f() catch; nothing end; r isa Type && !Base.has_free_typevars(r) && push!(out, r))
    keep(() -> Inc.subst(t.body, t.var, t.var.lb)); keep(() -> Inc.subst(t.body, t.var, t.var.ub))
    t.body isa DataType && for p in t.body.parameters
        p isa Type && Inc.has_var(p, t.var) && keep(() -> UnionAll(t.var, p))
    end
end

const TRIES = 1_000
fits(v, w, d) = !(w isa Type) ? holds_value(is_open(v.lb) ? Union{} : v.lb, is_open(v.ub) ? Any : v.ub) : (is_open(v.lb) || closed_le(v.lb, w)) && (is_open(v.ub) || closed_le(w, v.ub)) && !(d && !isconcretetype(w) && w !== Union{})
function candidates(x, vs, body, diag)
    base = unique!(Any[Union{}; parts!(Any[], x); reduce(vcat, (parts!(Any[], b) for v in vs for b in (v.lb, v.ub)); init = Any[])])
    types = Any[t for t in base if t isa Type]
    pool = unique!(Any[base; length(types) <= 8 ? Any[Union{a,b} for a in types for b in types] : Any[]])
    Any[is_length(body, v) ? Any[0:4;] : Any[w for w in pool if fits(v, w, d)] for (v, d) in zip(vs, diag)]
end
function search_pool(x, vs, body, diag, pools, quick)
    total = prod(length, pools; init = 1)
    ix = ones(Int, length(vs))
    for _ in 1:min(total, TRIES)
        ws = Any[p[i] for (p, i) in zip(pools, ix)]
        (try holds(x, vs, body, ws, diag; quick, checked = true) catch; false end) && return ws
        for j in eachindex(ix)
            (ix[j] += 1) <= length(pools[j]) && break
            ix[j] = 1
        end
    end
    total > TRIES ? missing : nothing
end

# The type of a random value of the closed type `t`: `t` itself where none is known, nothing if there is none, because
# no type satisfies the bounds of a `where`
no_values(t::UnionAll) = !is_open(t.var.lb) && !is_open(t.var.ub) && !closed_le(t.var.lb, t.var.ub)
respelled(t) = t isa DataType && !isempty(t.parameters) && t.parameters[1] isa Type && !Inc.is_tuple_type(t) ?      # equal, with a `where`
    (S = TypeVar(:S, t.parameters[1], t.parameters[1]); UnionAll(S, t.name.wrapper{S,t.parameters[2:end]...})) : t
const SOME = Any[Int, Int8, Bool, Float64, String, Nothing, Char, Tuple{}, Tuple{Int}, Base.RefValue{Int}, Val{1},
                 Core.TypeEgal{Int}, Core.TypeEgal{Ref}, Core.TypeEgal{Union{Int,String}}, Core.TypeEgal{Union{}}]
const OF_KIND = Dict{Any,Any}(DataType => Any[Int, Integer, Ref{Int}], Union => Any[Union{Int,String}], UnionAll => Any[Ref, Vector],
                              Core.TypeofBottom => Any[Union{}])
function value_type(t, rng)
    haskey(OF_KIND, t) && return Core.TypeEgal{rand(rng, OF_KIND[t])}
    t isa Union && return value_type(rand(rng, Bool) ? t.a : t.b, rng)
    t isa UnionAll && return (i = instance(t, rng); i !== nothing ? value_type(i, rng) : no_values(t) ? nothing : t)
    Inc.is_some_Type(t) && return Core.TypeEgal{Inc.is_typeeq(t) && rand(rng) < 0.3 ? respelled(Inc.tparam(t)) : Inc.tparam(t)}
    if Inc.is_tuple_type(t)
        es = Any[]
        for p in t.parameters
            Inc.is_vararg(p) || (push!(es, value_type(p, rng)); continue)
            for _ in 1:(Inc.va_N(p) isa Int ? Inc.va_N(p) : rand(rng, 0:3)); push!(es, value_type(Inc.va_T(p), rng)); end
        end
        return any(isnothing, es) ? nothing : Tuple{es...}
    end
    t isa DataType && !isconcretetype(t) || return t
    t.name === Base.typename(Ref) && return Base.RefValue{t.parameters[1]}
    c = Any[s for s in SOME if s <: t]
    isempty(c) ? t : rand(rng, c)
end

# Any[value or nothing]: what the search says each variable is, for a member of the left side
function suggested(x, y, vs)
    ans, env = try verdict_env(x, y; budget = STEP_BUDGET) catch; (:crash, nothing) end
    ans === :yes || return nothing
    Any[(d = defined_value(s); d !== nothing ? something(d) : s isa Core.SimpleVector && s[1] isa TypeVar ? s[1].ub : v.ub) for (s, v) in zip(env, vs)]
end
# :certified, :witnessed, :sampled, :suspect, :unclear or :unknown for a yes;
# :refuted, :open, :unclear or :unknown for a no
const RNG = Xoshiro(29)
function certified(m, y, vs, body, diag, s)
    s !== nothing && !any(is_open, s) && (try holds(m, vs, body, s, diag) catch; false end)
end
# Is there a witness for `m`? `quick`: this Julia's `<:` may rule values out, wrongly now and then.
function witness(m, vs, body, diag, pools, s, quick)
    ps = s === nothing ? pools : Any[is_open(t) || !fits(v, t, d) ? p : unique!(Any[t; p]) for (v, t, d, p) in zip(vs, s, diag, pools)]
    w = search_pool(m, vs, body, diag, ps, quick)
    quick && w === nothing && (w = search_pool(m, vs, body, diag, Any[first(p, 6) for p in ps], false))
    w === missing ? :unknown : w === nothing ? :none : :witnessed
end
function judge(x, y, ans)
    vs, body = open_vars(y)
    isempty(vs) && Inc.var_free(x) && Inc.var_free(y) && return Inc.included(x, y) == ans ? (ans ? :certified : :open) : ans ? :suspect : :refuted
    strict, loose = [diagonal(body, v, true) for v in vs], [diagonal(body, v, false) for v in vs]
    pools = nothing
    out = ans ? :certified : :refuted
    for m in members(x)
        s = suggested(m, y, vs)
        certified(m, y, vs, body, strict, s) && continue
        pools === nothing && (pools = candidates(x, vs, body, strict))
        w = witness(m, vs, body, strict, pools, s, true)
        w === :witnessed && (ans && out === :certified && (out = :witnessed); continue)
        strict != loose && (certified(m, y, vs, body, loose, s) || witness(m, vs, body, loose, candidates(x, vs, body, loose), s, true) === :witnessed) && return :unclear
        ans || return w === :unknown ? :unknown : :open
        for _ in 1:12
            v = value_type(m, RNG)
            v === nothing && continue
            sv = suggested(v, y, vs)
            certified(v, y, vs, body, strict, sv) && continue
            witness(v, vs, body, strict, candidates(v, vs, body, strict), sv, false) === :witnessed && continue
            strict != loose && (certified(v, y, vs, body, loose, sv) || witness(v, vs, body, loose, candidates(v, vs, body, loose), sv, false) === :witnessed) && return :unclear
            return w === :unknown ? :unknown : :suspect
        end
        out = :sampled
    end
    out
end

const CAUSES = [(:closed_search,), (:left_numbers,), (:tuple_reps,), (:left_numbers, :tuple_reps), (:lb_shortcut,), (:gt_shortcut,), (:exit_unchecked,), (:declared_unchecked,),
                (:lb_shortcut, :exit_unchecked), (:diag_scope,), (:type_leaf,), (:any_length,), (:offset_vars,), (:flag_leaks,), (:pointers,),
                (:meet_opaque,), (:limit_slow,), (:env_prune,), (:kind_cap,), (:whole_vararg,), (:outer_taint,), (:env_diag,)]
function cause(x, y, ans)
    for ks in CAUSES
        old = [FEATURES[k] for k in ks]
        foreach(k -> FEATURES[k] = false, ks)
        r = bounded(x, y)
        foreach((k, o) -> FEATURES[k] = o, ks, old)
        (r === !ans || ans && r === :refused) && return join(ks, "+")
    end
    "none of the switches"
end

function instance(t, rng)       # a closed left side: `t` with its variables replaced within their bounds
    vs, body = open_vars(t)
    P = Any[Int, String, Float64, Real, Integer, Union{Int,String}, Union{Int,Float64}, Ref{Int}, Ref, Tuple{Int}, Union{}]
    for k in 1:14               # at random, then at the upper and at the lower bounds
        ws = Any[v.name in (:N, :M) ? rand(rng, 0:3) : k == 13 ? v.ub : k == 14 ? v.lb : rand(rng, P) for v in vs]
        any(is_open, ws) && continue
        r = try
            all(i -> !(ws[i] isa Type) || (put(vs[i].lb, vs, ws) <: ws[i] && ws[i] <: put(vs[i].ub, vs, ws)), eachindex(vs)) ? put(body, vs, ws) : nothing
        catch; nothing end
        r isa Type && r !== Union{} && !Base.has_free_typevars(r) && return r
    end
    nothing
end

function main_oracle()
    which = ARGS[1]
    k, n = length(ARGS) > 1 ? parse.(Int, split(ARGS[2], '/')) : (1, 1)
    U = universe(which); rng = Xoshiro(17)
    fixed = "fixed" in ARGS
    fixed && foreach(k -> FEATURES[k] = false, PROPOSED)
    X = Any[instance(u, rng) for u in U]
    c = Dict{Symbol,Int}(); by = Dict{String,Int}(); ex = Dict{String,String}(); npairs = noes = 0
    for i in k:n:length(X), y in U
        x = X[i]
        x === nothing && continue
        y isa UnionAll || continue
        ans = (fixed ? bounded : julia_sub)(x, y)
        ans isa Bool || (c[:unknown] = get(c, :unknown, 0) + 1; continue)
        npairs += 1
        # a no is only looked at when the heads could match
        v = !ans && Inc.obvious_subtype(x, y, y) === false ? :obvious : !ans && (noes += 1) % NO_SAMPLE != 0 ? :unsampled : judge(x, y, ans)
        c[v] = get(c, v, 0) + 1
        if v in (:suspect, :refuted)
            key = string(v == :suspect ? "yes without a witness: " : "no with a witness: ", cause(x, y, ans))
            by[key] = get(by, key, 0) + 1
            s = "$x  <:  $y"
            (!haskey(ex, key) || length(s) < length(ex[key])) && (ex[key] = s)
        end
    end
    println("RESULT ", which, fixed ? ":fixed" : "", " pairs ", npairs, " ", join((string(k, " ", get(c, k, 0)) for k in
        (:certified, :witnessed, :sampled, :suspect, :unclear, :refuted, :open, :unknown, :unsampled, :obvious)), " "), " end 0")
    for k in sort!(collect(keys(by))); println("  CAUSE ", by[k], " ", k, "   e.g. ", ex[k]); end
end

# A left side with variables is judged by instances: a yes must hold for each, and a no is suspect if each is
# in the right (no proof: the variable could still take a value that none of them is).
function noticed(x, y, ans)
    vs, _ = open_vars(x)
    isempty(vs) && return judge(x, y, ans)
    rng = Xoshiro(3)
    all_in = 0
    for _ in 1:(ans ? 200 : 40)
        i = instance(x, rng)
        i === nothing && continue
        r = judge(i, y, true)
        if ans
            r === :suspect && return :suspect
        else
            r in (:certified, :witnessed, :sampled) || return :open
            all_in += 1
        end
    end
    ans ? :certified : all_in > 0 ? :suspect : :unknown
end
function main_cases()
    n = hit = 0
    for c in CASES
        j = try c.x <: c.y catch; :throws end
        j === c.right && continue
        n += 1
        r = j isa Bool ? (try noticed(c.x, c.y, j) catch err; Symbol("crash:", typeof(err)) end) : :throws
        found = r in (:suspect, :refuted)
        hit += found
        println(found ? "noticed   " : "missed    ", rpad(r, 11), j === true ? "wrong yes  " : j === false ? "wrong no   " : "throws     ", c.bug, ": ", c.label)
    end
    println("RESULT cases wrong ", n, " noticed ", hit, " end 0")
end
function main_calls()
    names, byname = methods_by_name()
    k, n = length(ARGS) > 1 ? parse.(Int, split(ARGS[2], '/')) : (1, 1)
    c = Dict{Symbol,Int}(); ex = Dict{Symbol,String}(); turn = 0
    for f in names, m in byname[f], mi in instances(m)
        m.sig isa UnionAll || continue
        (turn += 1; mod1(turn, n) == k) || continue
        x, y = mi.specTypes, m.sig
        x isa DataType && x <: y || continue
        v = judge(x, y, true)
        c[v] = get(c, v, 0) + 1
        (!haskey(ex, v) || length(string(x)) + length(string(y)) < length(ex[v])) && (ex[v] = "$x  <:  $y")
    end
    println("RESULT calls ", join((string(k, " ", get(c, k, 0)) for k in (:certified, :witnessed, :sampled, :suspect, :unclear, :unknown)), " "), " end 0")
    for (k, s) in ex; k === :certified || println("  ", k, ": ", first(s, 600)); end
end
# Is the search's own environment a certificate? For the calls whose argument types are concrete, as at run time
# (`isdispatchtuple`), and for the others; `asked` counts those that need a closed query with a `where` inside.
function main_certificates()
    names, byname = methods_by_name()
    k, n = length(ARGS) > 1 ? parse.(Int, split(ARGS[2], '/')) : (1, 1)
    c = Dict{String,Int}(); ex = Dict{String,String}(); turn = 0
    for f in names, m in byname[f], mi in instances(m)
        m.sig isa UnionAll || continue
        (turn += 1; mod1(turn, n) == k) || continue
        x, y = mi.specTypes, m.sig
        x isa DataType && x <: y || continue
        vs, body = open_vars(y)
        diag = [diagonal(body, v, true) for v in vs]
        ASKED[] = 0
        ok = all(m -> certified(m, y, vs, body, diag, suggested(m, y, vs)), members(x))
        key = string(Base.isdispatchtuple(x) ? "concrete" : "abstract", !ok ? "_none" : ASKED[] == 0 ? "_certified" : "_asked")
        c[key] = get(c, key, 0) + 1
        s = string(x, "  <:  ", y)
        (!haskey(ex, key) || length(s) < length(ex[key])) && (ex[key] = s)
    end
    println("RESULT certificates ", join((string(a, b, " ", get(c, a * b, 0)) for a in ("concrete", "abstract") for b in ("_certified", "_asked", "_none")), " "), " end 0")
    for (k, s) in ex; endswith(k, "_certified") || println("  ", k, ": ", first(s, 600)); end
end
if abspath(PROGRAM_FILE) != @__FILE__       # included by builds.jl
elseif ARGS[1] == "cases"
    include(joinpath(@__DIR__, "heldout", "cases.jl")); main_cases()
elseif ARGS[1] == "calls"
    include(joinpath(@__DIR__, "realtypes.jl")); main_calls()
elseif ARGS[1] == "certificates"
    include(joinpath(@__DIR__, "realtypes.jl")); main_certificates()
else
    main_oracle()
end
