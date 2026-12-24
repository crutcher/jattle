# A reference model of rc1's `jl_type_morespecific` (src/subtype.c 7159-7860 at v1.14.0-rc1), on top of model.jl's `<:`.
# It follows the C function by function, and calls nothing of Julia's own subtyping or specificity.
#   more_specific(a, b)     what `Base.morespecific(a, b)` answers
# Each `<:` inside goes through `ask`. It uses the switches of FEATURES, so with PROPOSED off this is specificity over the
# `<:` that RFC 05 proposes; `ask` then throws `GaveUp` where that `<:` gives up.
isdefined(@__MODULE__, :SubModel) || include(joinpath(@__DIR__, "model.jl"))
module Specificity
using ..SubModel
using ..SubModel: same, istype, is_kind, is_kind_or_anytype, is_typeeq, is_some_Type, tparam, is_vararg, va_T, va_N, vararg_kind, is_tuple_type,
    has_free, has_var, subst, struct_equiv, obvious_subtype, equality_is_identity, super_named, is_va_tuple, is_typeofbottom_typealias,
    VA_NONE, VA_INT, VA_BOUND, VA_UNBOUND
export more_specific, more_specific_no_subtype, GaveUp, ASKED
@nospecialize
struct GaveUp <: Exception; why::String; end
const ASKED = Ref(0)
function ask(x, y)
    ASKED[] += 1
    r = try verdict(x, y; budget = 1_000_000) catch err; err isa Unsupported ? throw(GaveUp(string(err.what))) : rethrow() end
    r === :gave_up && throw(GaveUp("budget"))
    r === :yes
end
istv(t) = istype(t) || t isa TypeVar

# The variables whose `where` has been opened, innermost first: (var, how often its body uses it, the outer ones)
const Env = Union{Nothing,Tuple{TypeVar,Int,Any}}
function num_occurs(v, env)
    while env !== nothing
        env[1] === v && return env[2]
        env = env[3]
    end
    0
end
function count_occurs(t, v)
    t === v && return 1
    t isa Union && return max(count_occurs(t.a, v), count_occurs(t.b, v))
    t isa UnionAll && return t.var === v ? 0 : count_occurs(t.body, v)
    is_vararg(t) && isdefined(t, :T) && return count_occurs(t.T, v) + (isdefined(t, :N) ? count_occurs(t.N, v) : 0)
    is_some_Type(t) && return count_occurs(tparam(t), v)
    t isa DataType ? sum(p -> count_occurs(p, v), t.parameters; init = 0) : 0
end
opened(u, env) = (u.body, (u.var, count_occurs(u.body, u.var), env))
function wrapped(t, env)        # the opened variables put back
    while env !== nothing
        istv(t) && (t = UnionAll(env[1], t))
        env = env[3]
    end
    t
end

# ---- the quick answers before a search (count_missing_wrap, obvious_subtype_msp)
function count_missing_wrap(x, env)
    has_free(x) || return 0
    put = TypeVar[]
    while env !== nothing
        v = env[1]; need = 0
        for w in Iterators.reverse(put)
            need == 0 || break
            w === v ? (need = -1) : (has_var(w.lb, v) || has_var(w.ub, v)) && (need = 1)
        end
        (need == 0 ? has_var(x, v) : need == 1) && push!(put, v)
        env = env[3]
    end
    length(put)
end
function obvious(x, y, y0, wx, wy)
    if wx != 0 || wy != 0
        n = wx - wy
        while n > 0 && y isa UnionAll; y = y.body; n -= 1; end
        while n < 0 && x isa UnionAll; x = x.body; n += 1; end
        n > 0 && return obvious_subtype(Base.unwrap_unionall(x), y, y0) === false ? false : nothing
    end
    obvious_subtype(x, y, y0)
end
function sub(x, y, y0, env)
    (y === Any || x === Union{}) && return true
    (same(x, y) || (typeof(x) === typeof(y) && (y isa UnionAll || y isa Union) && struct_equiv(x, y))) && return true
    r = obvious(x, y, y0, count_missing_wrap(x, env), count_missing_wrap(y, env))
    r === nothing ? ask(wrapped(x, env), wrapped(y, env)) : r
end
function eq(a, b, a0, b0, env)
    istv(a) && istv(b) || return a === b
    (same(a, b) || (typeof(a) === typeof(b) && struct_equiv(a, b))) && return true
    a isa DataType && !isconcretetype(b) && ((a, b) = (b, a))
    wa, wb = count_missing_wrap(a, env), count_missing_wrap(b, env)
    ab = b === Any || a === Union{} ? true : obvious(a, b, b0, wa, wb); ab === false && return false
    ba = a === Any || b === Union{} ? true : obvious(b, a, a0, wb, wa); ba === false && return false
    a, b = wrapped(a, env), wrapped(b, env)
    (ab === true || ask(a, b)) && (ba === true || ask(b, a))
end
types_equal(a, b) = istype(a) && istype(b) ? eq(a, b, a, b, nothing) : a === b

# ---- tuples
function nth(ps, i)             # the i-th element (from 1), or nothing; a length `N` that is a number has its own end
    len = length(ps)
    len == 0 && return nothing
    i < len && return Some{Any}(ps[i])
    last = Base.unwrap_unionall(ps[len])
    if is_vararg(last)
        n = va_N(last)
        return n isa Int && i > len - 1 + n ? nothing : Some{Any}(va_T(last))
    end
    i == len ? Some{Any}(ps[len]) : nothing
end
function tuple_ms(c, p, c0, p0, inv, env)
    cs, ps = c.parameters, p.parameters; clen, plen = length(cs), length(ps)
    plen == 0 && return false
    clen == 0 && return true
    ckind = vararg_kind(cs[clen]); cva, pva = ckind > VA_INT, vararg_kind(ps[plen]) > VA_INT
    cdiag = pdiag = some = false; i = 1
    while true
        cva && pva && i > clen && i > plen && break
        ce, pe = nth(cs, i), nth(ps, i)
        if ce === nothing
            pe === nothing && break
            return true
        end
        if pe === nothing
            !cva && !some && return false
            break
        end
        ce, pe = something(ce), something(pe)
        ms(pe, ce, p0, c0, inv, env) && return false
        cdiag |= ce isa TypeVar && num_occurs(ce, env) > 1
        pdiag |= pe isa TypeVar && num_occurs(pe, env) > 1
        cva && pva && i >= clen && i >= plen && (some || (cdiag && !pdiag)) && return true
        better = ms(ce, pe, c0, p0, inv, env)
        if !better && !sub(ce, pe, p0, env)
            return some && cva && ckind == VA_BOUND && num_occurs(va_N(cs[clen]), env) > 1
        end
        !better && i == clen && clen == plen && !cva && pva && eq(ce, pe, c0, p0, env) &&
            ce isa TypeVar && pe isa TypeVar && !cdiag && pdiag && return false
        some |= better
        i += 1
    end
    cva && pva && clen > plen && (!pdiag || cdiag) && return true
    cva && !pva && !some && return false
    some || (cdiag && !pdiag)
end
function full_length(ps)
    n = length(ps)
    n == 0 && return 0
    l = Base.unwrap_unionall(ps[n])
    is_vararg(l) && va_N(l) isa Int ? n + va_N(l) - 1 : n
end
# `a` ends in a Vararg with a length variable and `b` has a fixed length: try `a` with that length. nothing: no difference
function fixed_length(a, b, a0, b0, swap, env)
    ps = a.parameters; n = length(ps)
    tail = full_length(b.parameters) - n + 1
    tail <= 0 && return nothing
    N = va_N(Base.unwrap_unionall(ps[n]))
    new = subst(a, N, tail)     # first, as in C: it throws for `Vararg{Union{},N}`
    any(i -> has_var(ps[i], N), 1:n-1) || return nothing
    eq(b, new, b0, a0, env) ? swap : swap ? ms(b, new, b0, a0, false, env) : ms(new, b, a0, b0, false, env)
end
function bottom_param(t)        # jl_is_typeofbottom_param: `Type{Union{}}`
    while true
        t = Base.unwrap_unionall(t)
        if t isa TypeVar
            t = t.ub
        elseif t isa Union
            bottom_param(t.a) || return false
            t = t.b
        else
            return is_typeofbottom_typealias(t)
        end
    end
end
function first_bottom(ps, qs)   # which tuple has `Type{Union{}}` where the other doesn't, leftmost first
    for i in 1:max(length(ps), length(qs))
        x, y = i <= length(ps) && bottom_param(ps[i]), i <= length(qs) && bottom_param(qs[i])
        x == y || return x - y
    end
    0
end

# ---- type_morespecific_
params_score(p, q, a0, b0, env) = (fp = has_free(p); fq = has_free(q);
    ms(p, q, a0, b0, true, env) && (p isa TypeVar || !fp || fq) ? 1 : ms(q, p, b0, a0, true, env) && (q isa TypeVar || !fq || fp) ? -1 :
    eq(p, q, a0, b0, env) ? (!fp && fq ? 1 : fp && !fq ? -1 : 0) : 0)
used_later(ps, i) = ps[i] isa TypeVar && any(j -> has_var(ps[j], ps[i]), i+1:length(ps))
function ms(a, b, a0, b0, inv::Bool, env)
    same(a, b) && return false
    if is_tuple_type(a) && is_tuple_type(b)
        m = first_bottom(a.parameters, b.parameters)
        m == 0 || return m > 0
        kind(t) = isempty(t.parameters) ? VA_NONE : vararg_kind(t.parameters[end])
        ak, bk = kind(a), kind(b)
        ak == VA_BOUND && bk < VA_BOUND && fixed_length(a, b, a0, b0, false, env) === true && return true
        bk == VA_BOUND && ak < VA_BOUND && fixed_length(b, a, b0, a0, true, env) === false && return false
        return tuple_ms(a, b, a0, b0, inv, env)
    end
    if !inv
        a === Any && return false
        b === Any && !(a isa TypeVar) && return true
    end
    if a isa Union
        b isa UnionAll && return (r = opened(b, env); ms(a, r[1], a0, b0, inv, r[2]))
        sub(b, a, a0, env) && return false
        ms(a.a, b, a0, b0, inv, env) || ms(a.b, b, a0, b0, inv, env) || return false
        return !(b isa Union && (ms(b.a, a, b0, a0, inv, env) || ms(b.b, a, b0, a0, inv, env)))
    end
    if is_some_Type(a) && !inv
        b === Core.TypeofBottom && return false
        p = tparam(a)
        if p isa TypeVar
            is_kind(b) && !sub(Any, p.ub, b0, env) && return true
        elseif p === Union{}
            sub(b, Type, Type, env) && return true
        elseif is_kind(b)
            return true
        end
    end
    if b isa Union
        a isa UnionAll && return (r = opened(a, env); ms(r[1], b, a0, b0, inv, r[2]))
        return (ms(a, b.a, a0, b0, inv, env) || ms(a, b.b, a0, b0, inv, env)) && !ms(b, a, b0, a0, inv, env)
    end
    if is_some_Type(a) && is_some_Type(b)
        p, q = tparam(a), tparam(b)
        !has_free(p) && !has_free(q) && !types_equal(p, q) && return false
        return params_score(p, q, a0, b0, env) == 1
    end
    if is_kind(a) && is_typeeq(b) && !inv
        q = tparam(b)
        q isa TypeVar && sub(Any, q.ub, b0, env) && return true
    end
    if a isa DataType && b isa DataType
        a === Core.TypeofBottom && is_kind_or_anytype(b) && return true
        t = a
        while t !== Any
            if t.name === b.name
                t === a || return true
                return datatype_ms(a, b, a0, b0, env)
            end
            t = supertype(t)
        end
        return false
    end
    if a isa TypeVar
        if b isa TypeVar
            return (ms(a.ub, b.ub, a0, b0, false, env) && !ms(a.lb, b.lb, a0, b0, false, env)) ||
                   (ms(b.lb, a.lb, b0, a0, false, env) && !ms(b.ub, a.ub, b0, a0, false, env))
        end
        istype(b) || return false
        if inv
            a.ub === Union{} && return true
            has_free(b) || return false
            eq(a.ub, b, a0, b0, env) && return num_occurs(a, env) >= 2
        elseif b === Any && a.ub === Any && num_occurs(a, env) >= 2
            return true
        end
        return ms(a.ub, b, a0, b0, false, env)
    end
    if b isa TypeVar
        istype(a) || return true
        if inv
            b.ub === Union{} && return false
            if has_free(a)
                ms(a, b.ub, a0, b0, false, env) && return true
                return eq(a, b.ub, a0, b0, env) && num_occurs(b, env) < 2
            end
            return !disjoint(a, b.ub) && !ms(b.ub, a, b0, a0, false, env)
        end
        return ms(a, b.ub, a0, b0, false, env)
    end
    a isa UnionAll && return (r = opened(a, env); ms(r[1], b, a0, b0, inv, r[2]))
    b isa UnionAll && return (r = opened(b, env); ms(a, r[1], a0, b0, inv, r[2]))
    false
end
function datatype_ms(a, b, a0, b0, env)     # the same type name: parameter by parameter
    ps, qs = a.parameters, b.parameters
    as = bs = 0; av = bv = adiag = bdiag = false
    for i in eachindex(ps)
        p, q = ps[i], qs[i]
        !has_free(p) && !has_free(q) && !types_equal(p, q) && return false
        r = params_score(p, q, a0, b0, env)
        r > 0 ? (as += 1) : r < 0 && (bs += 1)
        q isa TypeVar && !(p isa TypeVar) && !istype(p) ? (av = true) : p isa TypeVar && !(q isa TypeVar) && !istype(q) && (bv = true)
        adiag |= used_later(ps, i); bdiag |= used_later(qs, i)
    end
    av == bv || return av
    bs > as || bdiag > adiag ? false : as > bs || adiag > bdiag
end

# ---- the entry points, and `obviously_disjoint` as specificity asks it
function disjoint(a, b)
    (same(a, b) || a === Any || b === Any || a === Core.TypeofBottom) && return false
    isconcretetype(a) && isconcretetype(b) && equality_is_identity(a, b) && return true
    a, b = Base.unwrap_unionall(a), Base.unwrap_unionall(b)
    a isa Union && return disjoint(a.a, b) && disjoint(a.b, b)
    b isa Union && return disjoint(a, b.a) && disjoint(a, b.b)
    a isa DataType && b isa DataType || return a === Union{} || b === Union{}
    a.name === b.name || return super_named(a, b.name) === Any && super_named(b, a.name) === Any
    ps, qs = collect(Any, a.parameters), collect(Any, b.parameters); istuple = is_tuple_type(a)
    if istuple
        va, vb = is_va_tuple(ps), is_va_tuple(qs)
        va && pop!(ps); vb && pop!(qs)
    end
    for (p, q) in zip(ps, qs)
        (p isa TypeVar || q isa TypeVar) && continue
        if istype(p) && istype(q)
            istuple && (p === Union{} || q === Union{}) && continue
            disjoint(p, q) && return true
        elseif istype(p) || istype(q)
            (istype(p) ? p : q) === Any || return true
        elseif p !== q
            return true
        end
    end
    false
end
more_specific_no_subtype(a, b) = ms(a, b, a, b, false, nothing)
function more_specific(a, b)
    (disjoint(a, b) || has_free(a) || has_free(b)) && return false
    ask(b, a) && return false
    ask(a, b) || more_specific_no_subtype(a, b)
end
end
using .Specificity
