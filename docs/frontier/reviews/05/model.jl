# A reference model of Julia 1.14.0-rc1's `<:` with type variables (RFC 05, spike 1).
#
# A structured reading of `src/subtype.c` at v1.14.0-rc1, written for clarity: the forall-exists search
# over left and right union choices as bit stacks, variable bindings with bounds, occurrence counters,
# `invdepth`, and the diagonal rule. Covered: `Any`, `Union{}`, nominal types and their declared
# supertypes, invariant parameters, tuples with `Vararg` tails (unbounded, integer length, or a length
# variable `N` with its `Loffset` bookkeeping), unions, `UnionAll` and bounded variables, `Type{T}`
# (the 1.14 `TypeEq` kind) with its kind cover, `TypeEgal{T}`, the kinds and `AnyType`, plain values
# as parameters (`Val{1}`), the entry's `jl_obvious_subtype` fast answer (a release build returns it),
# and the spelling channel's "keep the pinned spelling" rule (it changes which `lb` object a pinned
# variable holds, and later steps compare bounds by pointer). Inputs may hold free type variables: a
# `where` is renamed as `unalias_unionall` and `may_capture_free_var` do.
# Left out: intersection, `envout` (static parameters) and what feeds only it (the bound channel
# `lb_certainty`, `pinned`, `intvalued`, `max_offset`), `lb_required` (it only gates the R-union pruning
# in `env_unchanged`), `obviously_unequal` (in `jl_types_equal`), dangling-var dispatch keys (never met
# with closed inputs, but modelled), and `TypeApp`.
#
# It uses Julia only for declarations (`supertype`, `isconcretetype`, `isabstracttype`), for structural
# walks (`has_free_typevars`, `has_typevar`, `unwrap_unionall`), for kinds (`typeof` of a type, `isa`
# against a kind), and to build types (`Union{a,b}`, `Core.apply_type`, `jl_new_typevar`). It never
# calls `<:`, `typeintersect`, or a `jl_subtype*` / `jl_obvious_subtype` / `jl_type_intersection*`.
# (Julia's own `Union{a,b}` and `apply_type` normalise closed parts with `jl_subtype` inside jltypes.c,
# as C's `simple_union` does: Julia can shape the objects the model sees, never its answer.)
#
# FEATURES switches individual pieces of the algorithm off, to measure which ones agreement needs.
module SubModel

export msub, FEATURES, Unsupported

struct Unsupported <: Exception
    what::String
end

const FEATURES = Dict{Symbol,Bool}(
    :diagonal => true,      # the diagonal rule in subtype_unionall
    :lsplit => true,        # a ∀ variable's union upper bound split into left choices
    :var_union => true,     # `Union <: ∃var` handled whole; `var <: Union` tried whole first
    :rsearch => true,       # right union choices enumerated (∃); off: only the first choice
    :lsearch => true,       # left union choices enumerated (∀); off: only the first choice
    :depth => true,         # ∃B∀A vs ∀A∃B ordering by invariant depth (depth0)
    :exact_meet => true,    # an ∃ variable's upper bound narrowed to an exact meet; off: keep the new bound
    :ccheck_scope => true,  # bound checks counted in their own consistency scope (cov_diag)
    :limit_slow => true,    # local ∀ search capped after 4 left states in a slow nested check
    :outer_taint => true,   # an outer ∃ bound mentioning an inner var across invariance fails
    :obvious => true,       # obviously_egal / obviously_in_union shortcuts
    :pointers => true,      # `==` on bounds is pointer identity, as in C; off: Julia's `===`
    :innervars => true,     # a var escaped through an outer ∃ bound stays ∀ over its bounds
    :meet_opaque => true,   # substitution doesn't enter a Meet, as rc1's jl_substitute_var skips `Intersect`
    # added with Vararg, Type{} and values
    :obvious_subtype => true, # jl_subtype_env returns jl_obvious_subtype's answer when it has one (NDEBUG)
    :struct_equiv => true,  # jl_subtype_env: alpha-equivalent UnionAll/Union/Type{} inputs are subtypes
    :env_diag => true,      # env_unchanged: a var that turned diagonal counts as a change (keeps R choices)
    :tuple_reps => true,    # subtype_tuple_tail: repeated identical elements checked at most twice / skipped
    :va_twice => true,      # Vararg{T1} <: Vararg{T2}: the element compared twice, for the diagonal rule
    :va_anytail => true,    # Tuple{...} <: Tuple{..., Vararg{Any}}: the element checks skipped
    :tuple_len_eq => true,  # forall_exists_equal: definite vs indefinite length tuples never equal
    :kind_cover => true,    # Type{T} <: Union{...}: the kind cover checked against the whole union
    :type_any => true,      # closed Type{X}/TypeEgal{X} <: Type: true without opening Type's var
    :unpin => true,         # typeeq_unpin_tvar: Type{T} with T's bounds equal answers like Type{lb}
    :widen_type => true,    # widen_Type_if_concrete: a diagonal var's Type{X} lower bound widened to its tag
    :typeeq_join => true,   # simple_join/meet/subtype: kinds absorb TypeEgal and Type{Union{}}, not Type{T}
    :spell_keep => true,    # var_gt/equal_var: a pinned var keeps its lb object (lb_spell, spell channel)
)
on(f) = FEATURES[f]

# ---- the environment

mutable struct VB
    var::TypeVar
    lb::Any
    ub::Any
    right::Bool        # existential: from the right side
    occurs_inv::Int
    occurs_cov::Int
    cov_diag::Int
    concrete::Bool
    depth0::Int
    body_inv::Bool     # the var occurs inside an invariant constructor in its UnionAll's body
    innervars::Vector{TypeVar}  # vars that left their scope through an outer ∃ bound (outermost only)
    lb_spell::Int      # spelling authority of the contribution that supplied the current `lb` object
end

mutable struct UState
    depth::Int
    more::Int
    used::Int
    bits::Vector{Bool}
end
UState() = UState(0, 0, 0, Bool[])
Base.copy(s::UState) = UState(s.depth, s.more, s.used, copy(s.bits))
function restore!(s::UState, t::UState)
    s.depth = t.depth; s.more = t.more; s.used = t.used; s.bits = copy(t.bits)
    nothing
end

# Certainty channels (jl_bound_certainty_t). Only the spelling channel reaches the boolean answer.
const BOUND_NONE, BOUND_PROXY, BOUND_EQ, BOUND_EGAL = 0, 1, 2, 3

mutable struct Env
    vars::Vector{VB}   # innermost last
    L::UState
    R::UState
    invdepth::Int
    steps::Int
    Loffset::Int       # length difference of two Varargs being equated: X = Y + Loffset
    spell::Int         # spell_channel
    value_descent::Bool  # inside a bound check on a closed x-term
    closed::Bool       # the top-level inputs have no free typevars (closed_inputs)
end
Env(closed = true) = Env(VB[], UState(), UState(), 0, 0, 0, BOUND_EGAL, false, closed)

const COV, INV, NONE = 1, 2, 0
const FUEL = 200_000

function lookup(e::Env, v)
    v isa TypeVar || return nothing
    for i in length(e.vars):-1:1
        e.vars[i].var === v && return e.vars[i]
    end
    nothing
end
# An escaped ("inner") variable: not bound, but quantified over its own bounds (lookup_binding's `inner`).
isinner(e::Env, v) = v isa TypeVar && on(:innervars) && any(b -> any(w -> w === v, b.innervars), e.vars)

const SavedVar = Tuple{Any,Any,Int,Int,Int,Int}   # lb, ub, occurs_inv, occurs_cov, cov_diag, lb_spell
struct Saved
    b::Vector{SavedVar}
    rdepth::Int
end
save(e::Env) = Saved(SavedVar[(v.lb, v.ub, v.occurs_inv, v.occurs_cov, v.cov_diag, v.lb_spell) for v in e.vars], e.R.depth)
function restore!(e::Env, s::Saved)
    for (v, t) in zip(e.vars, s.b)
        v.lb, v.ub, v.occurs_inv, v.occurs_cov, v.cov_diag, v.lb_spell = t
    end
    e.R.depth = s.rdepth
    nothing
end
get_cov(e) = [v.occurs_cov for v in e.vars]
set_cov!(e, c) = (for (v, x) in zip(e.vars, c); v.occurs_cov = x; end)
max_cov!(e, c) = (for (i, v) in enumerate(e.vars); i <= length(c) && (c[i] = max(c[i], v.occurs_cov)); end)

# ---- union choices: one bit per binary `Union` met, left (∀) and right (∃) separately

function setbit!(s::UState, i, v)
    while length(s.bits) <= i
        push!(s.bits, false)
    end
    s.bits[i+1] = v
end
getbit(s::UState, i) = i < length(s.bits) ? s.bits[i+1] : false
function pick_decision!(s::UState, R::Bool)
    if s.depth >= s.used
        setbit!(s, s.used, false); s.used += 1
    end
    ui = getbit(s, s.depth); s.depth += 1
    ui || (s.more = s.depth)        # the deepest choice still to try
    (R ? on(:rsearch) : on(:lsearch)) || (s.more = 0)
    ui
end
function next_state!(s::UState)
    s.more == 0 && return false
    s.used = s.more; setbit!(s, s.used - 1, true)
    true
end
function pick_element(u, s::UState, R::Bool)
    while u isa Union
        u = pick_decision!(s, R) ? u.b : u.a
    end
    u
end

# ---- structural helpers

# `Meet(a, b)`: an ∃ variable's upper bound when neither of `a`, `b` contains the other (1.14's `Intersect`).
struct Meet
    a::Any
    b::Any
end

# jl_is_type: the value's tag is a kind (TypeEq and TypeEgal are kinds in 1.14; TypeVar and Vararg aren't).
istype(t) = t isa DataType || t isa Union || t isa UnionAll || t isa Core.TypeEq || t isa Core.TypeEgal ||
            t isa Core.TypeofBottom
is_typeeq(t) = t isa Core.TypeEq
is_typeegal(t) = t isa Core.TypeEgal
is_some_Type(t) = is_typeeq(t) || is_typeegal(t)
tparam(t) = getfield(t, :T)                     # jl_typeeq_T / jl_typeegal_T
is_kind(t) = t === Union || t === DataType || t === UnionAll || t === Core.TypeEq || t === Core.TypeEgal ||
             t === Core.TypeofBottom
is_kind_or_anytype(t) = is_kind(t) || t === Core.AnyType
is_vararg(t) = t isa Core.TypeofVararg
va_T(v) = isdefined(v, :T) ? v.T : Any          # jl_unwrap_vararg
va_N(v) = isdefined(v, :N) ? v.N : nothing      # jl_unwrap_vararg_num
is_long(x) = x isa Int
egal(a, b) = a === b
const VA_NONE, VA_INT, VA_BOUND, VA_UNBOUND = 0, 1, 2, 3
function vararg_kind(v)
    is_vararg(v) || return VA_NONE
    N = va_N(v)
    N === nothing && return VA_UNBOUND
    is_long(N) ? VA_INT : VA_BOUND
end
is_tuple_type(t) = t isa DataType && t.name === Tuple.name
newtvar(name, lb, ub) = ccall(:jl_new_typevar, Any, (Any, Any, Any), name, lb, ub)  # no bound checks, as in C

has_free(t) = t isa TypeVar || (t isa Meet ? has_free(t.a) || has_free(t.b) :
    (istype(t) || is_vararg(t)) && Base.has_free_typevars(t))
has_var(t, v::TypeVar) = t === v || (t isa Meet ? has_var(t.a, v) || has_var(t.b, v) :
    (istype(t) || is_vararg(t)) && ccall(:jl_has_typevar, Cint, (Any, Any), t, v) != 0)
has_existential(t, e) = any(v -> v.right && has_var(t, v.var), e.vars)
is_existential_var(t, e) = t isa TypeVar && (b = lookup(e, t); b !== nothing && b.right)
# C's `==` on jl_value_t*: pointer identity. Julia's `===` is structural for the immutable Union, UnionAll
# and TypeEq (which 1.14 allocates afresh on every application), so the two differ for equal objects
# built apart, and rc1's answers follow the pointer.
ptr(x) = ccall(:jl_value_ptr, Ptr{Cvoid}, (Any,), x)
boxed_type(a) = a isa Union || a isa UnionAll || is_some_Type(a)
same(a, b) = a === b && (!boxed_type(a) || !on(:pointers) || ptr(a) == ptr(b))

function obviously_egal(a, b)
    same(a, b) && return true
    on(:obvious) || return false
    typeof(a) === typeof(b) || return false
    if a isa DataType
        a.name === b.name || return false
        (isconcretetype(a) || isconcretetype(b)) && return false
        length(a.parameters) == length(b.parameters) || return false
        return all(obviously_egal(x, y) for (x, y) in zip(a.parameters, b.parameters))
    elseif a isa Union || a isa Meet
        return obviously_egal(a.a, b.a) && obviously_egal(a.b, b.b)
    elseif a isa UnionAll
        return a.var === b.var && obviously_egal(a.body, b.body)
    elseif is_vararg(a)
        obviously_egal(va_T(a), va_T(b)) || return false
        na, nb = va_N(a), va_N(b)
        return (na === nothing && nb === nothing) || (na !== nothing && nb !== nothing && obviously_egal(na, nb))
    elseif is_some_Type(a)
        return obviously_egal(tparam(a), tparam(b))
    elseif a isa TypeVar
        return false
    end
    return !istype(a) && egal(a, b)
end

function obviously_in_union(u, x)
    x isa Union && return obviously_in_union(u, x.a) && obviously_in_union(u, x.b)
    u isa Union && return obviously_in_union(u.a, x) || obviously_in_union(u.b, x)
    obviously_egal(u, x)
end

# Concrete or quasi-concrete (Type{T}, TypeEgal{T}).
function is_leaf_bound(v)
    v === Union{} && return true
    v isa Meet && return false
    is_some_Type(v) && return true
    v isa DataType && return !isabstracttype(v) && isconcretetype(v)
    return !istype(v) && !(v isa TypeVar)
end
is_leaf_typevar(v::TypeVar) = is_leaf_bound(v.lb)

# Does `var` occur inside an invariant constructor in `t`? (var_occurs_inside with want_inv; a Vararg
# length and a Type{}/TypeEgal{} parameter are invariant, a Vararg element is not)
function occurs_inv(t, var::TypeVar, inv::Bool = false)
    t === var && return inv
    (t isa Union || t isa Meet) && return occurs_inv(t.a, var, inv) || occurs_inv(t.b, var, inv)
    if t isa UnionAll
        t.var === var && return false
        return occurs_inv(t.var.lb, var, inv) || occurs_inv(t.var.ub, var, inv) || occurs_inv(t.body, var, inv)
    end
    if t isa DataType
        tup = t.name === Tuple.name
        return any(p -> occurs_inv(p, var, inv || !tup), t.parameters)
    end
    if is_vararg(t)
        N = va_N(t)
        N !== nothing && occurs_inv(N, var, true) && return true
        return isdefined(t, :T) && occurs_inv(t.T, var, inv)
    end
    is_some_Type(t) && return occurs_inv(tparam(t), var, true)
    false
end
# Every occurrence of `var` in `t` is covariant: under tuples, unions and Vararg elements only, not
# inside a UnionAll, a Vararg length or a Type{} (var_occurs_covariant_only).
function covariant_only(t, var::TypeVar)
    t === var && return true
    t isa Union && return covariant_only(t.a, var) && covariant_only(t.b, var)
    t isa UnionAll && return !has_var(t, var)
    if t isa DataType
        t.name === Tuple.name && return all(p -> covariant_only(p, var), t.parameters)
        return !has_var(t, var)
    end
    if is_vararg(t)
        N = va_N(t)
        N !== nothing && has_var(N, var) && return false
        return covariant_only(va_T(t), var)
    end
    (is_some_Type(t) || t isa Meet) && return !has_var(t, var)
    true
end

function record!(vb, e::Env, param)
    vb === nothing && return
    if param == INV && e.invdepth > vb.depth0
        vb.occurs_inv = min(vb.occurs_inv + 1, 2)
    elseif param != NONE
        vb.occurs_cov = min(vb.occurs_cov + 1, 2)
    end
end
cov_count(vb) = max(vb.occurs_cov, on(:ccheck_scope) ? vb.cov_diag : 0)

# ---- Type{T}'s kind cover (subtype.c `typeeq_*`, after #62263): a superset of the kinds of the members
# of T's `==`-class; `Type{T} <: y` needs each of them in `y`.

const K_BOTTOM, K_DATATYPE, K_UNION, K_UNIONALL, K_TYPEEQ, K_TYPEEGAL, K_ALL = 1, 2, 4, 8, 16, 32, 63
const KIND_BITS = (K_BOTTOM, K_DATATYPE, K_UNION, K_UNIONALL, K_TYPEEQ, K_TYPEEGAL)
kind_datatype(bit) = bit == K_BOTTOM ? Core.TypeofBottom : bit == K_DATATYPE ? DataType : bit == K_UNION ? Union :
    bit == K_UNIONALL ? UnionAll : bit == K_TYPEEQ ? Core.TypeEq : Core.TypeEgal

# vars bound by UnionAlls inside the parameter itself (typeeq_varctx_t)
struct WEnv
    var::TypeVar
    pinned::Bool       # lb === ub
    prev::Union{WEnv,Nothing}
end
function wlookup(env, v)
    while env !== nothing
        env.var === v && return env
        env = env.prev
    end
    nothing
end
wbind(u::UnionAll, env) = WEnv(u.var, same(u.var.lb, u.var.ub), env)

# may a value of covariant position `p` be `==` to a union of incomparable components?
function typeeq_splittable(p, env)
    (p isa Union || is_vararg(p)) && return true
    if p isa TypeVar
        ctx = wlookup(env, p)
        ctx !== nothing && ctx.pinned && return typeeq_splittable(p.lb, env)
        ub = p.ub
        (has_free(ub) || !isconcretetype(ub)) && return true
        return typeeq_splittable(ub, env)
    end
    p isa UnionAll && return typeeq_splittable(p.body, wbind(p, env))
    p isa DataType && return p.name === Tuple.name && any(q -> typeeq_splittable(q, env), p.parameters)
    false
end
# may some instantiation of `p` be `Union{}`? (only outer-environment vars can do that)
function typeeq_bottomable(p, env)
    p === Union{} && return true
    if p isa TypeVar
        ctx = wlookup(env, p)
        ctx !== nothing && return ctx.pinned ? typeeq_bottomable(p.lb, env) : false
        return p.lb === Union{} || p.lb isa TypeVar
    end
    p isa Union && return typeeq_bottomable(p.a, env) && typeeq_bottomable(p.b, env)
    p isa UnionAll && return typeeq_bottomable(p.body, wbind(p, env))
    p isa DataType && p.name === Tuple.name && return any(q -> !is_vararg(q) && typeeq_bottomable(q, env), p.parameters)
    false
end
typeeq_union_arms_stable(t) = t isa Union ? typeeq_union_arms_stable(t.a) && typeeq_union_arms_stable(t.b) :
    t isa DataType || is_some_Type(t)
function typeeq_all_tuplish(t)
    t = Base.unwrap_unionall(t)
    t isa Union && return typeeq_all_tuplish(t.a) && typeeq_all_tuplish(t.b)
    is_tuple_type(t)
end
function count_occurs(t, v)
    t === v && return 1
    t isa Union && return max(count_occurs(t.a, v), count_occurs(t.b, v))
    t isa UnionAll && return t.var === v ? 0 : count_occurs(t.body, v)
    if is_vararg(t)
        isdefined(t, :T) && return count_occurs(t.T, v) + (va_N(t) === nothing ? 0 : count_occurs(va_N(t), v))
        return 0
    end
    is_some_Type(t) && return count_occurs(tparam(t), v)
    t isa DataType && return sum((count_occurs(p, v) for p in t.parameters); init = 0)
    0
end
function typeeq_kind_mask1(t, env)
    t === Union{} && return K_BOTTOM
    if t isa TypeVar
        ctx = wlookup(env, t)
        ctx === nothing && return K_ALL      # a bare environment var: the typevar rules handle it
        return typeeq_kind_mask1(ctx.pinned ? t.lb : t.ub, env)
    end
    if is_typeeq(t)
        tp = tparam(t)
        return K_TYPEEQ | (tp isa TypeVar || typeeq_bottomable(tp, env) ? K_DATATYPE : 0)
    end
    is_typeegal(t) && return K_TYPEEGAL
    if t isa DataType
        t === Core.TypeofBottom && return K_DATATYPE | K_TYPEEQ
        mask = K_DATATYPE
        if t.name === Tuple.name
            for p in t.parameters
                typeeq_splittable(p, env) && (mask |= K_UNION)
                !is_vararg(p) && typeeq_bottomable(p, env) && (mask |= K_BOTTOM)
            end
        end
        return mask
    end
    if t isa Union
        typeeq_union_arms_stable(t) || return K_ALL
        mask = K_UNION
        typeeq_all_tuplish(t) && (mask |= K_DATATYPE)
        collapse = has_free(t)
        abot, bbot = typeeq_bottomable(t.a, env), typeeq_bottomable(t.b, env)
        (abot || collapse) && (mask |= typeeq_kind_mask1(t.b, env))
        (bbot || collapse) && (mask |= typeeq_kind_mask1(t.a, env))
        abot && bbot && (mask |= K_BOTTOM)
        return mask
    end
    if t isa UnionAll
        same(t.var.lb, t.var.ub) && return typeeq_kind_mask1(t.body, WEnv(t.var, true, env))
        # the "wrapper-like" shape (`Vector`): its class holds UnionAll representatives only
        core = t; wrapperlike = true
        while core isa UnionAll
            v = core.var
            if !same(v.lb, v.ub) && (v.lb !== Union{} || has_free(v.ub) || count_occurs(core.body, v) != 1)
                wrapperlike = false; break
            end
            core = core.body
        end
        if wrapperlike && core isa DataType && core.name !== Tuple.name && core !== Core.TypeofBottom
            w = t
            while w isa UnionAll
                v = w.var
                if !same(v.lb, v.ub) && !any(p -> p === v, core.parameters)
                    wrapperlike = false; break
                end
                w = w.body
            end
            wrapperlike && return 0
        end
        return typeeq_kind_mask1(t.body, WEnv(t.var, false, env))
    end
    K_ALL
end
typeeq_kind_mask(t) = t === Union{} ? K_BOTTOM : K_UNIONALL | typeeq_kind_mask1(t, nothing)
function typeeq_kind_le(k::DataType, y)
    y isa DataType || return false
    while k !== Any
        k === y && return true
        k = supertype(k)
    end
    y === Any
end
typeeq_mask_le(mask, y) = all(b -> mask & b == 0 || typeeq_kind_le(kind_datatype(b), y), KIND_BITS)
# `Type{T} where lb<:T<:ub` with `lb == ub` ranges over exactly the class of `lb`
function typeeq_unpin_tvar(tp0)
    on(:unpin) || return tp0
    while tp0 isa TypeVar
        lb, ub = tp0.lb, tp0.ub
        if !same(lb, ub)
            (has_free(lb) || has_free(ub) || !types_equal(lb, ub)) && break
        end
        tp0 = lb
    end
    tp0
end
function collect_closed!(out, y)
    if y isa Union
        collect_closed!(out, y.a); collect_closed!(out, y.b)
    elseif length(out) < 32 && !has_free(y)
        push!(out, y)
    end
    out
end
union_has_kind_component(y) = y isa Union ? union_has_kind_component(y.a) || union_has_kind_component(y.b) :
    is_kind_or_anytype(y)
# Type{tp0} <: y for a union y: the cover of kinds against the union of y's closed components
function typeeq_subtype_kind_cover(tp0, y)
    mask = typeeq_kind_mask(tp0)
    kinds = Any[kind_datatype(b) for b in KIND_BITS if mask & b != 0]
    closed = collect_closed!(Any[], y)
    isempty(closed) && return false
    msub(Union{kinds...}, Union{closed...})
end
# Does `t` contain a typevar bound by an enclosing `where` of the query (typeeq_vars_bound_in_env)?
function vars_bound(t, e, wenv)
    t isa TypeVar && return lookup(e, t) !== nothing || isinner(e, t) || wlookup(wenv, t) !== nothing
    if t isa DataType
        Base.has_free_typevars(t) || return false
        return any(p -> vars_bound(p, e, wenv), t.parameters)
    end
    (t isa Union || t isa Meet) && return vars_bound(t.a, e, wenv) || vars_bound(t.b, e, wenv)
    if t isa UnionAll
        t.var.lb !== Union{} && vars_bound(t.var.lb, e, wenv) && return true
        t.var.ub !== Any && vars_bound(t.var.ub, e, wenv) && return true
        return vars_bound(t.body, e, wenv)
    end
    if is_vararg(t)
        va_N(t) !== nothing && vars_bound(va_N(t), e, wenv) && return true
        return isdefined(t, :T) && vars_bound(t.T, e, wenv)
    end
    is_some_Type(t) && return vars_bound(tparam(t), e, wenv)
    false
end
typeeq_is_dangling_key(t, e, wenv) = has_free(t) && !vars_bound(t, e, wenv)

# The concrete tag of a Type{X} that pins one object (widen_pinned_Type), and the diagonal-rule view of
# a lower bound with such wrappers widened to their tags (widen_Type_if_concrete, ∀ direction).
function widen_pinned_Type(t, e, wenv)
    is_typeegal(t) && return typeof(tparam(t))
    if is_typeeq(t) && !(tparam(t) isa TypeVar)
        X = tparam(t)
        X === Union{} && return Core.TypeofBottom
        has_free(X) && !vars_bound(X, e, wenv) && return typeof(X)
    end
    nothing
end
function widen_Type_if_concrete(t, e, wenv)
    w = widen_pinned_Type(t, e, wenv)
    if w === nothing && is_typeeq(t) && !(tparam(t) isa TypeVar)
        tag = typeof(tparam(t))
        typeeq_mask_le(typeeq_kind_mask(tparam(t)), tag) && (w = tag)
    end
    w === nothing || return w
    if t isa Union
        a, b = widen_Type_if_concrete(t.a, e, wenv), widen_Type_if_concrete(t.b, e, wenv)
        same(a, b) && return a
    end
    if t isa UnionAll
        body = widen_Type_if_concrete(t.body, e, WEnv(t.var, false, wenv))
        body !== t.body && !has_var(body, t.var) && return body
    end
    t
end

# ---- joins and meets of bounds (jltypes.c `simple_union`, `simple_intersect`, much simplified)

# jltypes.c `simple_subtype`: decided when closed; through a variable's upper bound on the left and
# its lower bound on the right (unless that is concrete); otherwise no.
function closed_sub(a, b)
    (a === Union{} || b === Any || egal(a, b)) && return true
    (a isa Meet || b isa Meet) && return false
    if !has_free(a) && !has_free(b)
        # issue #24521: Type{T}s whose typeof(T) differ aren't merged
        on(:typeeq_join) && is_typeeq(a) && is_typeeq(b) && typeof(tparam(a)) !== typeof(tparam(b)) && return false
        return msub(a, b)
    end
    a isa TypeVar && return closed_sub(a.ub, b)
    b isa TypeVar && return !is_leaf_bound(b.lb) && closed_sub(a, b.lb)
    # Type{Union{}} == TypeofBottom; no other Type{T} lies in a kind
    b === Core.TypeofBottom && on(:typeeq_join) && return is_typeeq(a) && tparam(a) === Union{}
    false
end
# a kind absorbs a TypeEgal{T} with that tag, and TypeofBottom absorbs Type{Union{}}: returns the kind
function kind_absorbs(k, t)
    on(:typeeq_join) || return false
    is_kind(k) && is_typeegal(t) && typeof(tparam(t)) === k && return true
    k === Core.TypeofBottom && is_typeeq(t) && tparam(t) === Union{}
end
function simple_join(a, b)
    (a === Union{} || b === Any || obviously_egal(a, b)) && return b
    (b === Union{} || a === Any) && return a
    (istype(a) || a isa TypeVar) && (istype(b) || b isa TypeVar) || return Any
    kind_absorbs(a, b) && return a
    kind_absorbs(b, a) && return b
    a isa TypeVar && obviously_egal(b, a.lb) && return a
    b isa TypeVar && obviously_egal(a, b.lb) && return b
    # simple_union: when each is below the other, the first wins
    sab, sba = closed_sub(a, b), closed_sub(b, a)
    sab && sba && return a
    sab && return b
    sba && return a
    a isa Meet || b isa Meet ? Any : Union{a, b}
end
function simple_meet(a, b, exact = on(:exact_meet))
    (a === Any || b === Union{} || obviously_egal(a, b)) && return b
    (b === Any || a === Union{}) && return a
    (a isa Meet || b isa Meet) && return exact ? Meet(a, b) : b
    (istype(a) || a isa TypeVar) && (istype(b) || b isa TypeVar) || return Union{}
    kind_absorbs(a, b) && return b
    kind_absorbs(b, a) && return a
    a isa TypeVar && obviously_egal(b, a.ub) && return a
    b isa TypeVar && obviously_egal(a, b.ub) && return b
    closed_sub(a, b) && return a
    closed_sub(b, a) && return b
    exact ? Meet(a, b) : b
end
# widen_intersect: a Meet over-approximated by a real type before it can leave subtype_unionall
# (simple_meet with overesi == 2; for two incomparable non-union operands that keeps `b`)
widen_meet(t) = t isa Meet ? simple_meet(widen_meet(t.a), widen_meet(t.b), false) : t

# ---- the entry point (jl_subtype_env without an environment)

function msub(x, y)
    (y === Any || x === Union{}) && return true
    same(x, y) && return true
    if on(:struct_equiv) && typeof(x) === typeof(y) && (y isa UnionAll || y isa Union || is_some_Type(y)) &&
       struct_equiv(x, y)
        return true
    end
    if on(:obvious_subtype)
        r = obvious_subtype(x, y, y)
        r === nothing || return r
    end
    e = Env(!has_free(x) && !has_free(y))
    forall_exists(x, y, e, NONE)
end

# jl_types_struct_equiv (builtins.c egal_types): alpha-equivalence; TypeEgal parameters compare names.
function struct_equiv(a, b, env = nothing, names = false)
    a === b && !boxed_type(a) && return true
    boxed_type(a) && boxed_type(b) && ptr(a) == ptr(b) && return true
    typeof(a) === typeof(b) || return false
    if a isa DataType
        a.name === b.name && length(a.parameters) == length(b.parameters) || return false
        return all(struct_equiv(p, q, env, names) for (p, q) in zip(a.parameters, b.parameters))
    elseif a isa TypeVar
        while env !== nothing
            env[1] === a && return env[2] === b
            env = env[3]
        end
        return false
    elseif a isa UnionAll
        names && a.var.name !== b.var.name && return false
        struct_equiv(a.var.lb, b.var.lb, env, names) && struct_equiv(a.var.ub, b.var.ub, env, names) || return false
        return struct_equiv(a.body, b.body, (a.var, b.var, env), names)
    elseif a isa Union
        return struct_equiv(a.a, b.a, env, names) && struct_equiv(a.b, b.b, env, names)
    elseif is_typeegal(a)
        return struct_equiv(tparam(a), tparam(b), env, true)
    elseif is_typeeq(a)
        return struct_equiv(tparam(a), tparam(b), env, names)
    elseif is_vararg(a)
        isdefined(a, :T) == isdefined(b, :T) || return false
        isdefined(a, :T) && !struct_equiv(a.T, b.T, env, names) && return false
        na, nb = va_N(a), va_N(b)
        na !== nothing && nb !== nothing && return struct_equiv(na, nb, env, names)
        return na === nothing && nb === nothing
    end
    egal(a, b)
end
# jl_types_equal, without its obviously_unequal fast reject
types_equal(a, b) = same(a, b) || (typeof(a) === typeof(b) && struct_equiv(a, b)) || (msub(a, b) && msub(b, a))

is_typeofbottom_typealias(t) = t === Core.TypeofBottom || (is_typeeq(t) && is_bottom_bound(tparam(t)))
function is_bottom_bound(T)
    while true
        if T isa TypeVar
            T = T.ub
        elseif T isa Union
            is_bottom_bound(T.a) || return false
            T = T.b
        else
            return T === Union{}
        end
    end
end

# compute the minimum bound on the number of concrete types below `t`: 0, 1 or many (2)
function concrete_min(t)
    t isa UnionAll && (t = Base.unwrap_unionall(t))
    t === Union{} && return 1
    is_some_Type(t) && return 0
    if t isa DataType
        isconcretetype(t) && return 1
        if t.name === Tuple.name
            count = 1
            for p in t.parameters
                n = concrete_min(p)
                n > 1 && return n
                n == 0 && (count = 0)
            end
            return count
        end
        return 2
    end
    (is_vararg(t) || t isa TypeVar) && return 0
    if t isa Union
        c = concrete_min(t.a)
        c > 1 && return c
        return c + concrete_min(t.b)
    end
    1
end
function find_var_body(t, v)
    if t isa UnionAll
        t.var === v && return t.body
        for s in (t.var.lb, t.var.ub, t.body)
            b = find_var_body(s, v); b === nothing || return b
        end
    elseif t isa Union
        b = find_var_body(t.a, v); b === nothing || return b
        return find_var_body(t.b, v)
    elseif is_vararg(t)
        if isdefined(t, :T)
            b = find_var_body(t.T, v); b === nothing || return b
            va_N(t) === nothing || return find_var_body(va_N(t), v)
        end
    elseif t isa DataType
        for p in t.parameters
            b = find_var_body(p, v); b === nothing || return b
        end
    end
    nothing
end
# jl_obvious_subtype: `true`/`false` when easily decided, `nothing` when not.
function obvious_subtype(x, y, y0)
    (same(x, y) || y === Any) && return true
    while x isa UnionAll
        if !(y isa UnionAll)
            r = obvious_subtype(Base.unwrap_unionall(x), y, y0)
            return r === false ? false : nothing
        end
        x = x.body; y = y.body
    end
    y isa UnionAll && (y = Base.unwrap_unionall(y))
    is_typeofbottom_typealias(x) && (x = Core.TypeofBottom)
    is_typeofbottom_typealias(y) && (y = Core.TypeofBottom)
    (same(x, y) || y === Any) && return true
    (x isa TypeVar || y isa TypeVar) && return nothing
    x === Union{} && return true
    y === Union{} && return false
    is_vararg(x) && return is_vararg(y) ? nothing : false
    if y isa Meet
        ka = obvious_subtype(x, y.a, y0); ka === false && return false
        kb = obvious_subtype(x, y.b, y0); kb === false && return false
        return ka === true && kb === true ? true : nothing
    end
    x isa Meet && return nothing
    (!istype(x) || !istype(y)) && return egal(x, y)
    if is_typeegal(x)
        A = tparam(x)
        is_typeegal(y) && return egal(A, tparam(y))
        y isa DataType && return obvious_subtype(typeof(A), y, y0)
        return nothing
    end
    is_typeegal(y) && return false
    if x isa Union
        obvious_subtype(x.a, y, y0) === true && obvious_subtype(x.b, y, y0) === true && return true
        return nothing
    end
    if y isa Union
        ra = obvious_subtype(x, y.a, y0)
        if ra !== nothing
            ra && return true
            return obvious_subtype(x, y.b, y0)
        end
        obvious_subtype(x, y.b, y0) === true && return true
        return nothing
    end
    x === Any && return false
    if is_typeeq(y) && !is_typeeq(x) && x isa DataType && x !== Core.TypeofBottom
        t0 = tparam(y)
        t0 isa TypeVar && return is_kind_or_anytype(x) ? nothing : false
        is_typeeq(t0) || return false
    end
    (y isa DataType && x isa DataType) || return nothing
    istuple = y.name === Tuple.name
    iscov = istuple
    uncertain = false
    if x.name !== y.name
        temp = x
        while temp.name !== y.name
            temp = supertype(temp)
            temp === Any && return false
        end
        return obvious_subtype(temp, y, y0) === true ? true : nothing
    end
    if !iscov && !Base.has_free_typevars(x)
        obvious_subtype(x.name.wrapper, y, y0) === true && return true
    end
    npx, npy = length(x.parameters), length(y.parameters)
    vx = vy = VA_NONE; vxt = nothing
    nxe, nye = npx, npy
    if istuple
        if npx > 0
            xva = x.parameters[npx]; vx = vararg_kind(xva)
            if vx != VA_NONE
                vxt = va_T(xva); nxe -= 1
                vx == VA_INT && (nxe += va_N(xva))
            end
        end
        if npy > 0
            yva = y.parameters[npy]; vy = vararg_kind(yva)
            if vy != VA_NONE
                nye -= 1
                vy == VA_INT && (nye += va_N(yva))
            end
        end
        if nxe != nye || (vx != VA_NONE && vx != VA_INT) || (vy != VA_NONE && vy != VA_INT)
            if vy == VA_NONE || vy == VA_INT
                (vx == VA_NONE || vx == VA_INT || vx == VA_UNBOUND || nxe > nye || npx > nye) && return false
            end
            nxe < nye && return false
            uncertain = true
        end
    elseif npx != npy
        return false
    end
    i = 0     # 0-based, as in C
    while i < npy - (vy == VA_NONE ? 0 : 1)
        a = i >= npx - (vx == VA_NONE ? 0 : 1) ? vxt : x.parameters[i+1]
        b = y.parameters[i+1]
        if iscov || b isa TypeVar
            r = obvious_subtype(a, b, y0)
            if r !== nothing
                r || return false
                has_free(b) && (uncertain = true)
            else
                uncertain = true
            end
        elseif !obviously_egal(a, b)
            r = obvious_subtype(a, b, y0)
            if r !== nothing
                r || return false
                has_free(b) && (uncertain = true)
            else
                uncertain = true
            end
            r2 = has_free(b) ? nothing : obvious_subtype(b, a, y0)
            if r2 !== nothing
                r2 || return false
                has_free(a) && (uncertain = true)
            else
                uncertain = true
            end
        end
        i += 1
    end
    if i < nxe
        # elements left in x, checked against y's Vararg tail
        a1 = (vx != VA_NONE && i >= npx - 1) ? vxt : x.parameters[i+1]
        b = va_T(y.parameters[i+1])
        if b isa TypeVar
            body = find_var_body(y0, b)
            body === nothing && (body = y0)
            occurs_inv(body, b) && return nothing
        end
        # diagonal rule for 2 or more elements: they must all be concrete on the LHS
        nxe > npy && b isa TypeVar && is_leaf_typevar(b) && concrete_min(a1) > 1 && return false
        a1u = Base.unwrap_unionall(a1)
        if is_typeegal(a1u) || (is_typeeq(a1u) && tparam(a1u) === Union{})
            a1 = typeof(tparam(a1u))
        end
        while i < nxe
            a = (vx != VA_NONE && i >= npx - 1) ? vxt : x.parameters[i+1]
            if i > npy && b isa TypeVar && is_leaf_typevar(b)
                a2 = a; au = Base.unwrap_unionall(a)
                if is_typeegal(au) || (is_typeeq(au) && tparam(au) === Union{})
                    a2 = typeof(tparam(au))
                end
                if !obviously_egal(a1, a2)
                    if (isconcretetype(a1) && obvious_subtype(a2, a1, y0) === false) ||
                       (isconcretetype(a2) && obvious_subtype(a1, a2, y0) === false)
                        return false
                    end
                    uncertain = true
                end
            end
            r = obvious_subtype(a, b, y0)
            if r !== nothing
                r || return false
                has_free(b) && (uncertain = true)
            else
                uncertain = true
            end
            i += 1
        end
    end
    uncertain ? nothing : true
end

function forall_exists(x, y, e::Env, param)
    se = save(e)
    e.L.used = 0
    while true
        s = exists(x, y, e, se, param)
        (!s || !next_state!(e.L)) && return s
        se = save(e)
    end
end

function exists(x, y, e::Env, se::Saved, param)
    e.R.used = 0
    while true
        e.R.depth = 0; e.R.more = 0; e.L.depth = 0; e.L.more = 0
        sub(x, y, e, param) && return true
        restore!(e, se)
        next_state!(e.R) || return false
    end
end

# A nested ∀∃ check inside an invariant parameter or a bound check (local_forall_exists_subtype).
function local_forall_exists(x, y, e::Env, param, limit_slow::Int)
    oldRmore = e.R.more
    on(:obvious) && obviously_in_union(y, x) && return true
    kindx, kindy = !has_free(x), !has_free(y)
    kindx && kindy && return msub(x, y)
    has_exists = (!kindx && has_existential(x, e)) || (!kindy && has_existential(y, e))
    if !has_exists
        oldR = copy(e.R)
        e.L.used = e.R.used = 0; e.L.depth = e.R.depth = 0; e.L.more = e.R.more = 0
        s = forall_exists(x, y, e, param)
        restore!(e.R, oldR)
        return s
    end
    if is_existential_var(x, e) != is_existential_var(y, e)
        cov_entry = get_cov(e); cov_max = copy(cov_entry)
        e.L.used = 0
        local s
        while true
            e.L.more = 0; e.L.depth = 0
            set_cov!(e, cov_entry)
            s = sub(x, y, e, param)
            max_cov!(e, cov_max)
            (!s || !next_state!(e.L)) && break
        end
        s && set_cov!(e, cov_max)
        return s
    end
    limit = limit_slow == -1 ? (kindx || kindy) : limit_slow == 1
    limit &= on(:limit_slow)
    se = save(e)
    cov_entry = get_cov(e)
    cov_max = copy(cov_entry)
    count = 0; limited = false; ini_count = 0; latestL = UState()
    local s
    while true
        count = ini_count
        cov_max = get_cov(e)
        ini_count == 0 ? (e.L.used = 0) : restore!(e.L, latestL)
        while true
            e.L.more = 0; e.L.depth = 0
            count < 4 && (count += 1)
            set_cov!(e, cov_entry)
            s = sub(x, y, e, param)
            max_cov!(e, cov_max)
            limit && count == 4 && (limited = true)
            (!s || !next_state!(e.L)) && break
            if limited || e.R.more == oldRmore
                ini_count = count
                latestL = copy(e.L)
                set_cov!(e, cov_max)
                se = save(e)
                e.R.more = oldRmore
            end
        end
        (s || e.R.more == oldRmore) && break
        next_state!(e.R)
        restore!(e, se)
        e.R.more = oldRmore
    end
    s && set_cov!(e, cov_max)
    if s && e.R.more > oldRmore && (limited || unchanged(e, se))
        e.R.more = oldRmore
    end
    s
end
# env_unchanged: no ∃ bound changed (by pointer), and no ∃ var turned diagonal.
function unchanged(e, se)
    for (v, t) in zip(e.vars, se.b)
        v.right || continue
        (same(v.lb, t[1]) && same(v.ub, t[2])) || return false
        if on(:env_diag)
            is_leaf_typevar(v.var) && cov_count(v) > 1 && max(t[4], t[5]) <= 1 && !v.body_inv && return false
        end
    end
    true
end

is_indefinite_length_tuple_type(x) = (x = Base.unwrap_unionall(x); is_tuple_type(x) &&
    !isempty(x.parameters) && vararg_kind(x.parameters[end]) == VA_UNBOUND)
function is_definite_length_tuple_type(x)
    x isa TypeVar && (x = x.ub)
    x = Base.unwrap_unionall(x)
    is_tuple_type(x) || return false
    isempty(x.parameters) && return true
    k = vararg_kind(x.parameters[end])
    k == VA_NONE || k == VA_INT
end

# Invariant parameters: x == y as a two-way local check (forall_exists_equal).
function forall_exists_equal(x, y, e::Env)
    obviously_egal(x, y) && return true
    if on(:tuple_len_eq) && ((is_indefinite_length_tuple_type(x) && is_definite_length_tuple_type(y)) ||
                             (is_definite_length_tuple_type(x) && is_indefinite_length_tuple_type(y)))
        return false
    end
    if x isa DataType && y isa DataType
        x.name === y.name || return false
        x.name === Tuple.name || return sub(x, y, e, INV)
    end
    if x isa Union && y isa Union && !pick_decision!(e.R, true)
        return forall_exists_equal(x.a, y.a, e) && forall_exists_equal(x.b, y.b, e)
    end
    e.Loffset == 0 && y isa TypeVar && istype(x) && return equal_var(y, x, e)
    if e.Loffset == 0 && x isa TypeVar && y isa TypeVar
        xx, yy = lookup(e, x), lookup(e, y)
        if xx !== nothing && !xx.right && yy !== nothing && yy.right && (!on(:depth) || yy.depth0 >= xx.depth0)
            record!(xx, e, INV); record!(xx, e, NONE)
            return equal_var(y, x, e)
        end
    end
    oldL = copy(e.L)
    s = local_forall_exists(x, y, e, INV, -1)
    if s
        e.Loffset = -e.Loffset
        s = local_forall_exists(y, x, e, NONE, 0)
        e.Loffset = -e.Loffset
    end
    restore!(e.L, oldL)
    s
end

function equal_var(v::TypeVar, x, e::Env)
    v === x && return true
    vb = lookup(e, v)
    record!(vb, e, INV)
    if vb === nothing
        isinner(e, v) || return x === v
        return local_forall_exists(x, v.lb, e, INV, has_free(x) ? 0 : 1) && local_forall_exists(v.ub, x, e, NONE, 0)
    end
    if !vb.right
        return local_forall_exists(x, vb.lb, e, INV, has_free(x) ? 0 : 1) &&
               local_forall_exists(vb.ub, x, e, NONE, 0)
    end
    if same(vb.lb, x)
        vb.lb_spell = max(vb.lb_spell, e.spell)
        return var_lt(v, x, e, NONE, vb)
    end
    ccheck(x, vb.ub, e) || return false
    !same(vb.ub, x) && !ccheck(vb.lb, x, e) && return false
    pinned = same(vb.lb, vb.ub) && vb.lb !== Union{}
    lb = same(vb.ub, x) ? simple_join(vb.lb, x) : x
    if on(:spell_keep) && pinned && same(lb, x) && e.spell <= vb.lb_spell
        # keep vb.lb: `x` respells the pinned value, and its spelling is no more authoritative
    elseif !same(vb.lb, lb)
        vb.lb = lb; vb.lb_spell = e.spell
    end
    vb.ub = x
    true
end

# A bound check, in its own left-union and consistency scope (subtype_ccheck).
function ccheck(x, y, e::Env)
    is_long(x) && is_long(y) && return x == y + e.Loffset
    same(x, y) && return true
    x === Union{} && istype(y) && return true
    y === Any && istype(x) && return true
    x isa Union && egal(x, y) && return true
    x === Any && y isa DataType && return false
    on(:obvious) && obviously_in_union(y, x) && return true
    if y isa Meet
        return ccheck(x, y.a, e) && ccheck(x, y.b, e)
    end
    oldL = copy(e.L)
    saved = get_cov(e)
    on(:ccheck_scope) && set_cov!(e, zeros(Int, length(saved)))
    saved_spell, saved_descent = e.spell, e.value_descent
    if has_free(x)
        e.spell = min(e.spell, BOUND_PROXY)    # a typevar bound proxy, not a value of the query
    else
        e.value_descent = true
    end
    s = local_forall_exists(x, y, e, COV, 1)
    e.spell, e.value_descent = saved_spell, saved_descent
    if on(:ccheck_scope)
        for (i, v) in enumerate(e.vars)
            i <= length(saved) || break
            v.cov_diag = max(v.cov_diag, v.occurs_cov)
            v.occurs_cov = saved[i]
        end
    end
    restore!(e.L, oldL)
    s
end

function subtype_left_var(x, y, e::Env, param)
    is_long(x) && is_long(y) && return x == y + e.Loffset
    same(x, y) && !(y isa UnionAll) && return true
    x === Union{} && istype(y) && return true
    y === Any && istype(x) && return true
    x isa Union && egal(x, y) && return true
    x === Any && y isa DataType && return false
    sub(x, y, e, param)
end

# Forall variables' covariant counts are reset while their own bound is checked.
function with_forall_scope(f, e::Env)
    saved = get_cov(e)
    for v in e.vars
        v.right || (v.occurs_cov = 0)
    end
    s = f()
    for (i, v) in enumerate(e.vars)
        i <= length(saved) || break
        if !v.right
            v.cov_diag = max(v.cov_diag, v.occurs_cov)
            v.occurs_cov = saved[i]
        end
    end
    s
end

singleton_sub(v, a) = a === v || a === Any || (a isa Union && (singleton_sub(v, a.a) || singleton_sub(v, a.b)))
sub_singleton(a, v) = a === v || a === Union{} || (a isa Union && sub_singleton(a.a, v) && sub_singleton(a.b, v))

# A length variable compared with a shifted length: only a var, Union{} or Any can be (var_lt/var_gt).
offset_reject(e, a) = e.Loffset != 0 && !(a isa TypeVar) && a !== Union{} && a !== Any

# b <: a, for a variable b
function var_lt(b::TypeVar, a, e::Env, param, bb)
    bb === nothing && return isinner(e, b) ? subtype_left_var(b.ub, a, e, param) : singleton_sub(b, a)
    record!(bb, e, param)
    offset_reject(e, a) && return false
    bb.right || return with_forall_scope(() -> subtype_left_var(bb.ub, a, e, param), e)
    same(bb.ub, a) && return true
    (bb.lb === Union{} && !istype(a) && !(a isa TypeVar)) || ccheck(bb.lb, a, e) || return false
    bb.ub = simple_meet(bb.ub, a)
    true
end

# a <: b, for a variable b
function var_gt(b::TypeVar, a, e::Env, param, bb)
    bb === nothing && return isinner(e, b) ? subtype_left_var(a, b.lb, e, param) : sub_singleton(a, b)
    record!(bb, e, param)
    offset_reject(e, a) && return false
    bb.right || return with_forall_scope(() -> subtype_left_var(a, bb.lb, e, param), e)
    if same(bb.lb, a)
        bb.lb_spell = max(bb.lb_spell, e.spell)
        return true
    end
    if !(bb.ub === Any && !istype(a) && !(a isa TypeVar))
        ccheck(a, bb.ub, e) || return false
    end
    pinned = same(bb.lb, bb.ub) && bb.lb !== Union{}
    lb = simple_join(bb.lb, a)
    if on(:spell_keep) && pinned && same(lb, a) && e.spell <= bb.lb_spell
        # keep bb.lb: `a` respells the pinned value
    elseif !same(bb.lb, lb)
        bb.lb = lb; bb.lb_spell = e.spell
    end
    true
end

# subtype_var: a length met under a nonzero Loffset is shifted before it reaches the variable.
function subtype_var(b::TypeVar, a, e::Env, R::Bool, param, bb)
    if e.Loffset != 0 && is_long(a)
        old = R ? -e.Loffset : e.Loffset
        e.Loffset = 0
        s = R ? var_gt(b, a + old, e, param, bb) : var_lt(b, a + old, e, param, bb)
        e.Loffset = R ? -old : old
        return s
    end
    R ? var_gt(b, a, e, param, bb) : var_lt(b, a, e, param, bb)
end

# unalias_unionall: rename if the var is already bound, occurs in a bound that changed, or escaped
function unalias(u::UnionAll, e::Env)
    for v in Iterators.reverse(e.vars)
        if v.var === u.var || (!same(v.lb, v.var.lb) && has_var(v.lb, u.var)) ||
           (!same(v.ub, v.var.ub) && has_var(v.ub, u.var)) || any(w -> w === u.var, v.innervars)
            return rename(u)
        end
    end
    u
end
# may_capture_free_var: a free input typevar with u's var identity isn't in `e.vars`
may_capture_free_var(t, v, e) = !(t isa DataType && !has_free(t)) && !e.closed && has_var(t, v)

function sub_unionall(t, u::UnionAll, e::Env, R::Bool, param)
    u = unalias(u, e)
    may_capture_free_var(t, u.var, e) && (u = rename(u))
    vb = VB(u.var, u.var.lb, u.var.ub, R, 0, 0, 0, false, e.invdepth, occurs_inv(u.body, u.var), TypeVar[], BOUND_NONE)
    push!(e.vars, vb)
    if R
        ans = sub(t, u.body, e, param)
    else
        if on(:lsplit) && vb.lb === Union{} && vb.ub isa Union && !vb.body_inv && covariant_only(u.body, u.var)
            vb.ub = pick_element(vb.ub, e.L, false)
        end
        ans = sub(u.body, t, e, param)
    end
    diagonal = on(:diagonal) && cov_count(vb) > 1 && !vb.body_inv
    # the diagonal check sees a Type{X} lower bound widened to its tag, when that tag holds all of it
    concrete_lb = diagonal && vb.occurs_inv == 0 && on(:widen_type) ? widen_Type_if_concrete(vb.lb, e, nothing) : vb.lb
    if ans && (vb.concrete || (diagonal && is_leaf_bound(u.var.lb)))
        if vb.concrete && !diagonal && !is_leaf_bound(vb.ub)
            ans = false
        elseif vb.lb isa TypeVar
            w = lookup(e, vb.lb)
            w === nothing || (w.concrete = true)
        elseif !is_leaf_bound(concrete_lb)
            ans = false
        end
    end
    pop!(e.vars)
    ans || return false
    vb.ub = widen_meet(vb.ub)
    # Outer ∃ bounds that mention this variable: through an invariant constructor they can't hold
    # for every value of it, unless it was pinned to one value.
    for w in e.vars
        w.right || continue
        if has_var(w.ub, vb.var) || has_var(w.lb, vb.var)
            on(:outer_taint) && w.depth0 != vb.depth0 && !same(vb.lb, vb.ub) && return false
            if same(vb.lb, vb.ub)
                val = vb.lb
            else
                val = newtvar(vb.var.name, vb.lb, vb.ub)
                push!(e.vars[1].innervars, val)
            end
            w.ub = subst(w.ub, vb.var, val)
            w.lb = subst(w.lb, vb.var, val)
        end
    end
    true
end

function rename(u::UnionAll)
    v = TypeVar(u.var.name, u.var.lb, u.var.ub)
    UnionAll(v, subst(u.body, u.var, v))
end
# Structural substitution of `x` for `v` in `t`, rebuilding through Julia's constructors (which
# normalize as jl_instantiate_type_in_env does: `Vararg{T,2}` expands, `Type{}` is allocated afresh).
function subst(t, v::TypeVar, x)
    t === v && return x
    t isa Meet && return on(:meet_opaque) ? t : Meet(subst(t.a, v, x), subst(t.b, v, x))
    has_var(t, v) || return t
    t isa Union && return Union{subst(t.a, v, x), subst(t.b, v, x)}
    if t isa UnionAll
        w = t.var
        lb, ub = subst(w.lb, v, x), subst(w.ub, v, x)
        nw = lb === w.lb && ub === w.ub ? w : newtvar(w.name, lb, ub)
        body = subst(t.body, v, x)
        nw === w || (body = subst(body, w, nw))
        return UnionAll(nw, body)
    end
    if t isa DataType
        ps = Any[subst(p, v, x) for p in t.parameters]
        return t.name === Tuple.name ? Tuple{ps...} : Core.apply_type(t.name.wrapper, ps...)
    end
    if is_vararg(t)
        T = subst(va_T(t), v, x)
        return va_N(t) === nothing ? Core.apply_type(Vararg, T) : Core.apply_type(Vararg, T, subst(va_N(t), v, x))
    end
    is_typeeq(t) && return Core.apply_type(Type, subst(tparam(t), v, x))
    is_typeegal(t) && return Core.apply_type(Core.TypeEgal, subst(tparam(t), v, x))
    t
end

# ---- tuples (subtype_tuple, subtype_tuple_tail, subtype_tuple_varargs, check_vararg_length)

# check n <: (length of vararg type v): N bound to n, both ways, as an invariant parameter
function check_vararg_length(v, n::Int, e::Env)
    N = va_N(v)
    N === nothing && return true
    e.invdepth += 1
    ans = sub(n, N, e, INV) && sub(N, n, e, NONE)
    e.invdepth -= 1
    ans
end

# the element check of a tuple position (subtype_tuple_tail's and subtype_tuple_varargs's shared shape)
function tuple_elem(xi, yi, e::Env, param)
    if (e.R.depth == 0 ? !has_free(xi) : (xi isa DataType && isconcretetype(xi))) && !has_free(yi)
        return msub(xi, yi)          # a separable sub-formula, decided on its own (jl_subtype)
    end
    sub(xi, yi, e, param)
end

function sub_tuple_varargs(vtx, vty, lastx, lasty, vx, vy, x_reps, e::Env, param)
    xp0, xp1 = va_T(vtx), va_N(vtx)
    yp0, yp1 = va_T(vty), va_N(vty)
    xlv = xp1 isa TypeVar ? lookup(e, xp1) : nothing
    ylv = yp1 isa TypeVar ? lookup(e, yp1) : nothing
    xl = xlv !== nothing ? xlv.lb : xp1
    yl = ylv !== nothing ? ylv.lb : yp1
    elems = true
    if xp1 === nothing
        # unconstrained on the left, a fixed length on the right
        yl !== nothing && is_long(yl) && return false
    elseif is_long(xl) && xl + 1 == vx
        # the left is exhausted: the right must be too, or unbounded (then its length is set to 0)
        if yl !== nothing
            is_long(yl) && return yl + 1 == vy
        else
            elems = false
        end
    end
    if elems
        x_same = vx > 1 || (lastx !== nothing && obviously_egal(xp0, lastx))
        y_same = vy > 1 || (lasty !== nothing && obviously_egal(yp0, lasty))
        x_reps = y_same && x_same ? x_reps + 1 : 1
        if x_reps > 2 && on(:tuple_reps)
            # an identical type on the left needn't be compared to the same element more than twice
        elseif on(:tuple_reps) && x_same && e.R.depth == 0 && y_same && !has_free(xp0) && !has_free(yp0)
            # repeated elements
        elseif (e.R.depth == 0 ? !has_free(xp0) : (xp0 isa DataType && isconcretetype(xp0))) && !has_free(yp0)
            msub(xp0, yp0) || return false
        else
            # in Vararg{T1} <: Vararg{T2}, check twice to simulate several arguments (the diagonal rule)
            sub(xp0, yp0, e, param) || return false
            if x_reps < 2 && on(:va_twice)
                sub(xp0, yp0, e, COV) || return false
            end
        end
    end
    # constrain_length:
    yp1 === nothing && return true
    if xp1 === nothing
        yl2 = yp1; ylv2 = nothing
        if yl2 isa TypeVar
            ylv2 = lookup(e, yl2)
            ylv2 === nothing || (yl2 = ylv2.lb)
        end
        is_long(yl2) && return false     # x's length is free, y's is now fixed
        if ylv2 !== nothing
            (ylv2.depth0 != e.invdepth || ylv2.lb !== Union{} || ylv2.ub !== Any) && return false
        end
        # set N's lower bound to Any (`intvalued` reads that as "any Int", for envout only)
        e.invdepth += 1
        ans = sub(Any, yp1, e, INV)
        e.invdepth -= 1
        return ans
    end
    # Vararg{T,N} <: Vararg{T2,N2}: equate N and N2
    e.invdepth += 1
    bx = xp1 isa TypeVar ? lookup(e, xp1) : nothing
    by = yp1 isa TypeVar ? lookup(e, yp1) : nothing
    bx !== nothing && is_long(bx.lb) && (xp1 = bx.lb)
    by !== nothing && is_long(by.lb) && (yp1 = by.lb)
    if is_long(xp1) && is_long(yp1)
        ans = xp1 - vx == yp1 - vy
    else
        if is_long(xp1) && vx != vy
            xp1 = xp1 + vy - vx; vx = vy
        end
        if is_long(yp1) && vy != vx
            yp1 = yp1 + vx - vy; vy = vx
        end
        e.Loffset = vx - vy
        ans = forall_exists_equal(xp1, yp1, e)
        e.Loffset = 0
    end
    e.invdepth -= 1
    ans
end

function sub_tuple_tail(xd::DataType, yd::DataType, e::Env, param)
    lx, ly = length(xd.parameters), length(yd.parameters)
    i = j = vx = vy = 0; x_reps = 1          # 0-based positions, as in C
    lastx = lasty = nothing; xi = yi = nothing
    while true
        if i < lx
            xi = xd.parameters[i+1]
            i == lx - 1 && (vx != 0 || is_vararg(xi)) && (vx += 1)
        end
        if j < ly
            yi = yd.parameters[j+1]
            j == ly - 1 && (vy != 0 || is_vararg(yi)) && (vy += 1)
        end
        i >= lx && break
        all_varargs = vx != 0 && vy != 0
        if !all_varargs && vy == 1 && on(:va_anytail) && va_T(yi) === Any
            # Tuple{...} <: Tuple{..., Vararg{Any, _}}: fast path all the type checks away
            xi = xd.parameters[lx]
            if is_vararg(xi)
                all_varargs = true
                vy += lx - i - 1
                vx = 1
            else
                break
            end
        end
        all_varargs && return sub_tuple_varargs(xi, yi, lastx, lasty, vx, vy, x_reps, e, param)
        j >= ly && return vx != 0
        xi = vx != 0 ? va_T(xi) : xi
        yi = vy != 0 ? va_T(yi) : yi
        x_same = vx > 1 || (lastx !== nothing && obviously_egal(xi, lastx))
        y_same = vy > 1 || (lasty !== nothing && obviously_egal(yi, lasty))
        x_reps = y_same && x_same ? x_reps + 1 : 1
        if x_reps > 2 && on(:tuple_reps)
            # an identical type on the left needn't be compared to the same element more than twice
        elseif on(:tuple_reps) && x_same && e.R.depth == 0 &&
               ((y_same && !has_free(xi) && !has_free(yi)) ||
                (same(yi, lastx) && vx == 0 && vy != 0 && xi isa DataType && isconcretetype(xi)))
            # repeated elements
        else
            tuple_elem(xi, yi, e, param) || return false
        end
        lastx = xi; lasty = yi
        (i < lx - 1 || vx == 0) && (i += 1)
        (j < ly - 1 || vy == 0) && (j += 1)
    end
    # in Tuple{...,tn} <: Tuple{...,Vararg{T,N}}, check (lx+1-ly) <: N
    if vy != 0 && vx == 0 && lx + 1 >= ly
        check_vararg_length(yi, lx + 1 - ly, e) || return false
    end
    true
end

function sub_tuple(xd::DataType, yd::DataType, e::Env, param)
    # tuple compatibility by length only (fast path)
    lx, ly = length(xd.parameters), length(yd.parameters)
    lx == 0 && ly == 0 && return true
    vvx = vvy = VA_NONE; xbb = nothing; xva = yva = nothing
    if lx > 0
        xva = xd.parameters[lx]; vvx = vararg_kind(xva)
        vvx == VA_BOUND && (xbb = lookup(e, va_N(xva)))
    end
    if ly > 0
        yva = yd.parameters[ly]; vvy = vararg_kind(yva)
    end
    if vvx != VA_NONE && vvx != VA_INT && (xbb === nothing || !is_long(xbb.lb))
        if vvx == VA_UNBOUND || (xbb !== nothing && !xbb.right)
            # unbounded on the left: bounded on the right fails, and so does a longer right (N may be 0)
            (vvy == VA_NONE || vvy == VA_INT) && return false
            lx < ly && return false
        elseif vvy == VA_NONE && !check_vararg_length(xva, ly + 1 - lx, e)
            return false
        end
    else
        nx = lx
        if vvx == VA_INT
            nx += va_N(xva) - 1
        elseif xbb !== nothing && is_long(xbb.lb)
            nx += xbb.lb - 1
        end
        ny = ly
        if vvy == VA_INT
            ny += va_N(yva) - 1
        elseif vvy != VA_NONE
            ny -= 1
        end
        if vvy == VA_NONE || vvy == VA_INT
            nx != ny && return false
        else
            ny > nx && return false
        end
    end
    param == NONE && (param = COV)
    sub_tuple_tail(xd, yd, e, param)
end

# The main case analysis (subtype in subtype.c), in its order.
function sub(x, y, e::Env, param)
    (e.steps += 1) > FUEL && throw(Unsupported("fuel"))
    x isa Meet && throw(Unsupported("Meet on the left"))
    (is_vararg(x) || is_vararg(y)) && throw(Unsupported("bare Vararg"))
    if x isa Union
        obviously_egal(x, y) && return true
        if on(:var_union) && e.R.depth == 0 && y isa TypeVar && !has_free(x)
            yb = lookup(e, y)
            if yb === nothing || !yb.right || !has_existential(yb.ub, e)
                return subtype_var(y, x, e, true, param, yb)
            end
        end
        x = pick_element(x, e.L, false)
    end
    if y isa Union
        on(:obvious) && obviously_in_union(y, x) && return true
        # Type{T}'s members straddle kinds: Type{Int} <: Union{DataType,UnionAll} holds, though
        # neither branch alone does
        if on(:kind_cover) && is_typeeq(x) && union_has_kind_component(y)
            xp0 = typeeq_unpin_tvar(tparam(x))
            if !(xp0 isa TypeVar) && !typeeq_is_dangling_key(xp0, e, nothing) && typeeq_subtype_kind_cover(xp0, y)
                return true
            end
        end
        x isa UnionAll && return sub_unionall(y, x, e, false, param)
        ui = true
        if x isa TypeVar && on(:var_union)
            xx = lookup(e, x)
            ui = ((xx !== nothing && xx.right) || has_free(y)) && pick_decision!(e.R, true)
        end
        ui && (y = pick_element(y, e.R, true))
    end
    y isa Meet && return sub(x, y.a, e, param) && sub(x, y.b, e, param)
    if x isa TypeVar
        if y isa TypeVar
            x === y && return true
            xx, yy = lookup(e, x), lookup(e, y)
            xin, yin = xx === nothing && isinner(e, x), yy === nothing && isinner(e, y)
            xx === nothing && !xin && yy === nothing && !yin && return false
            xub = xx !== nothing ? xx.ub : xin ? x.ub : x
            ylb = yy !== nothing ? yy.lb : yin ? y.lb : y
            xr = xx !== nothing && xx.right
            yr = yy !== nothing && yy.right
            if xr
                if yr && var_outside(e, x, y)
                    record!(xx, e, param)
                    return var_gt(y, x, e, param, yy)
                end
                if yy !== nothing
                    record!(yy, e, param)
                    on(:depth) && !yr && xx.depth0 < yy.depth0 && return var_lt(x, yy.lb, e, param, xx)
                end
                return var_lt(x, y, e, param, xx)
            elseif yr
                if xx !== nothing
                    record!(xx, e, param)
                    on(:depth) && yy.depth0 < xx.depth0 && return var_gt(y, xx.ub, e, param, yy)
                end
                return var_gt(y, x, e, param, yy)
            end
            xx === nothing && !xin && return singleton_sub(x, y)
            yy === nothing && !yin && return sub_singleton(xub, y)
            return sub(xub, y, e, param) || sub(x, ylb, e, param)
        end
        xb = lookup(e, x)
        if y isa UnionAll
            xub = xb !== nothing ? xb.ub : isinner(e, x) ? x.ub : x
            (xb === nothing || !xb.right) && !same(xub, y) && return sub_unionall(x, y, e, true, param)
        end
        return subtype_var(x, y, e, false, param, xb)
    end
    y isa TypeVar && return subtype_var(y, x, e, true, param, lookup(e, y))
    y === Any && !has_free(x) && return true
    x === Union{} && !has_free(y) && return true
    ux, uy = Base.unwrap_unionall(x), Base.unwrap_unionall(y)
    if (x !== ux || y !== uy) && y !== Any && ux isa DataType && uy isa DataType
        uy === Any && return true
        xd = ux
        while xd !== Any && xd.name !== uy.name
            xd = supertype(xd)
        end
        xd === Any && return false
    end
    if x isa UnionAll
        same(x, y) && return true
        return sub_unionall(y, x, e, false, param)
    end
    # every member of a closed Type{X}/TypeEgal{X} is a type, so bare `Type` holds
    if on(:type_any) && y isa UnionAll && ptr(y) == ptr(Type) && is_some_Type(x) && !has_free(x)
        return true
    end
    y isa UnionAll && return sub_unionall(x, y, e, true, param)
    if is_typeegal(x)
        # the sole instance A: === for TypeEgal{B}, == for Type{B}, else through typeof(A)
        A = tparam(x)
        is_typeegal(y) && return egal(A, tparam(y))
        if is_typeeq(y)
            saved = e.spell
            e.spell = min(e.spell, BOUND_EQ)
            e.invdepth += 1
            ans = forall_exists_equal(A, tparam(y), e)
            e.invdepth -= 1
            e.spell = saved
            return ans
        end
        return sub(typeof(A), y, e, param)
    end
    is_typeegal(y) && return false
    if x === Core.TypeofBottom && is_typeeq(y)
        e.invdepth += 1
        ans = forall_exists_equal(Union{}, tparam(y), e)
        e.invdepth -= 1
        return ans
    end
    if is_typeeq(x) && is_typeeq(y)
        saved = e.spell
        param != INV && !e.value_descent && (e.spell = min(e.spell, BOUND_EQ))
        e.invdepth += 1
        ans = forall_exists_equal(tparam(x), tparam(y), e)
        e.invdepth -= 1
        e.spell = saved
        return ans
    end
    if is_typeeq(x) && y isa DataType
        (y === Core.AnyType || y === Any) && return true
        tp0 = typeeq_unpin_tvar(tparam(x))
        if !(tp0 isa TypeVar)
            typeeq_is_dangling_key(tp0, e, nothing) && return sub(typeof(tp0), y, e, param)
            # Type{T} <: y iff every possible tag of a U == T lies in y (#33136, #62141)
            return typeeq_mask_le(typeeq_kind_mask(tp0), y)
        end
        # Type{T}, T a variable: every instance is a type, so this is AnyType <: y
        return sub(Core.AnyType, y, e, param)
    end
    if x isa DataType && is_typeeq(y) && x !== Core.TypeofBottom
        tp0 = tparam(y)
        if tp0 isa TypeVar
            # kinds and AnyType are below Type but no narrower Type{T'}: answer as for Type <: Type{T}
            is_kind_or_anytype(x) || return false
            return sub(Type, y, e, param)
        end
        # Type{Type{T}} with an unbounded existential T holds every Type{X} value
        if is_typeeq(tp0)
            inner = tparam(tp0)
            vb = inner isa TypeVar ? lookup(e, inner) : nothing
            if vb !== nothing && vb.right && vb.lb === Union{} && vb.ub === Any
                return sub(x, Core.TypeEq, e, param)
            end
        end
        return false
    end
    if x isa DataType && y isa DataType
        x === y && return true
        y === Any && return true
        xd = x
        while xd !== Any && xd.name !== y.name
            xd = supertype(xd)
        end
        xd === Any && return false
        xd.name === Tuple.name && return sub_tuple(xd, y, e, param)
        e.invdepth += 1
        ans = true
        for (xi, yi) in zip(xd.parameters, y.parameters)
            if !(same(xi, yi) || forall_exists_equal(xi, yi, e))
                ans = false
                break
            end
        end
        e.invdepth -= 1
        return ans
    end
    istype(y) && return x === Union{}
    is_long(x) && is_long(y) && return x == y + e.Loffset
    egal(x, y)
end

function var_outside(e::Env, x::TypeVar, y::TypeVar)
    for i in length(e.vars):-1:1
        e.vars[i].var === x && return false
        e.vars[i].var === y && return true
    end
    false
end

end # module
