# Julia 1.14's specificity (`jl_type_morespecific`, src/subtype.c) for Stage A's types, rule by rule,
# with `<:` as a parameter (#638; docs/design/dispatch.md). With Julia's `<:` it agreed with
# `Base.morespecific` on 300,000 fuzzed pairs. The `types` oracle's `ms` uses it only where Julia's
# `<:` departs from set inclusion (ADR 0001, case 0005: a `Vararg` on the left isn't split by length):
# there Jattle answers by Julia's rules with the fixed `<:`, `issub_split`.

const KINDS = Any[DataType, Union, UnionAll, Core.TypeEq, Core.TypeofBottom]
const TB = Core.TypeofBottom
iskind(t) = any(k -> t === k, KINDS)
isTy(t) = t isa Core.TypeEq                       # Type{X}: not a datatype in 1.14
isnominal(t) = t isa DataType && !(t <: Tuple) && t !== Any
istuple(t) = t isa DataType && t !== Union{} && t <: Tuple && t.name === Tuple.name
isdt(t) = t isa DataType                          # nominal, Any, tuples (not Type{X}, Bottom, Union)
isva(t) = istuple(t) && !isempty(t.parameters) && t.parameters[end] isa Core.TypeofVararg
fixed(t) = isva(t) ? collect(t.parameters[1:end-1]) : collect(t.parameters)
rest(t) = t.parameters[end].T
nparams(t) = length(t.parameters)
comps(u) = Base.uniontypes(u)
# The right-nested arms: Union{a, b...} is Union(a, Union{b...}).
arm_a(u) = u.a
arm_b(u) = u.b

ancestor(a, b) = (a = supertype(a); while true; a === b && return true; a === Any && return false; a = supertype(a); end)

function od(a, b)
    (a === b || a === Any || b === Any) && return false
    a === TB && return false
    if isconcretetype(a) && isconcretetype(b)
        return true
    end
    a isa Union && return all(c -> od(c, b), comps(a))
    b isa Union && return all(c -> od(a, c), comps(b))
    if isdt(a) && isdt(b)
        ta, tb = istuple(a), istuple(b)
        if ta != tb || (!ta && a !== b)
            # different names: disjoint unless one is a declared supertype of the other
            return !(ta || tb) ? !(ancestor(a, b) || ancestor(b, a)) : true
        end
        if ta
            fa, fb = fixed(a), fixed(b)
            for i in 1:min(length(fa), length(fb))
                (fa[i] === Union{} || fb[i] === Union{}) && continue
                od(fa[i], fb[i]) && return true
            end
        end
        return false
    end
    (a === Union{} || b === Union{}) && return true
    return false
end

isbotparam(t) = t isa Union ? all(isbotparam, comps(t)) : (t === TB || (isTy(t) && t.parameters[1] === Union{}))
function botfirst(a, b)
    pa, pb = collect(a.parameters), collect(b.parameters)
    for i in 1:max(length(pa), length(pb))
        xa = i <= length(pa) && !(pa[i] isa Core.TypeofVararg) && isbotparam(pa[i])
        xb = i <= length(pb) && !(pb[i] isa Core.TypeofVararg) && isbotparam(pb[i])
        xa != xb && return xa ? 1 : -1
    end
    0
end

nth(t, i) = (f = fixed(t); i <= length(f) ? f[i] : (isva(t) ? rest(t) : nothing))

function tuple_ms(c, p, inv, sub)
    plen = nparams(p); plen == 0 && return false
    clen = nparams(c); clen == 0 && return true
    cva, pva = isva(c), isva(p)
    some = false
    i = 1
    while true
        (cva && pva && i > clen && i > plen) && break
        ce, pe = nth(c, i), nth(p, i)
        if ce === nothing
            pe === nothing && break
            return true
        end
        if pe === nothing
            (!cva && !some) && return false
            break
        end
        ms_(pe, ce, inv, sub) && return false
        (cva && pva && i >= clen && i >= plen && some) && return true
        cms = ms_(ce, pe, inv, sub)
        (!cms && !sub(ce, pe)) && return false
        cms && (some = true)
        i += 1
    end
    (cva && pva && clen > plen) && return true
    (cva && !pva && !some) && return false
    some
end

function ms_(a, b, inv, sub)
    a === b && return false
    if istuple(a) && istuple(b)
        m = botfirst(a, b)
        m != 0 && return m > 0
        return tuple_ms(a, b, inv, sub)
    end
    if !inv
        a === Any && return false
        b === Any && return true
    end
    if a isa Union
        sub(b, a) && return false
        if ms_(arm_a(a), b, inv, sub) || ms_(arm_b(a), b, inv, sub)
            if b isa Union && (ms_(arm_a(b), a, inv, sub) || ms_(arm_b(b), a, inv, sub))
                return false
            end
            return true
        end
        return false
    end
    if isTy(a) && !inv
        b === TB && return false
        x = a.parameters[1]
        if x === Union{}
            sub(b, Type) && return true
        elseif iskind(b)
            return true
        end
    end
    if b isa Union
        if ms_(a, arm_a(b), inv, sub) || ms_(a, arm_b(b), inv, sub)
            return !ms_(b, a, inv, sub)
        end
        return false
    end
    if isTy(a) && isTy(b)
        x, y = a.parameters[1], b.parameters[1]
        (sub(x, y) && sub(y, x)) || return false
        return ms_(x, y, true, sub)
    end
    if isdt(a) && isdt(b)
        a === TB && (iskind(b) || b === Core.AnyType) && return true
        return isnominal(a) && isnominal(b) && ancestor(a, b)
    end
    false
end

ms_model(a, b, sub) = !od(a, b) && !sub(b, a) && (sub(a, b) || ms_(a, b, false, sub))

# ---- `<:` as set inclusion, for the types the generator makes

# Whether `x` has a piece to split: a union, a `Vararg` tuple with at most `k` fixed elements (a longer
# one is the long piece, which Jattle's `var_atoms` keeps whole too), or a tuple with such an element.
splittable(x, k) = x isa Union || (istuple(x) && ((isva(x) && length(fixed(x)) <= k) || any(e -> splittable(e, k), fixed(x))))

# One level of pieces of a splittable `x`, which partition it: a union's members; a tuple's pieces at
# its first splittable element; else its `Vararg` split into each length up to `k`, and the long piece.
function pieces1(x, k)
    x isa Union && return Any[Base.uniontypes(x)...]
    f = fixed(x)
    tail = isva(x) ? Any[Vararg{rest(x)}] : Any[]
    i = findfirst(e -> splittable(e, k), f)
    if i === nothing
        r = rest(x)
        return Any[[Tuple{f..., fill(r, n - length(f))...} for n in length(f):k]; Tuple{f..., fill(r, k + 1 - length(f))..., Vararg{r}}]
    end
    Any[Tuple{f[1:i-1]..., p, f[i+1:end]..., tail...} for p in pieces1(f[i], k)]
end

# `x <: y` as set inclusion: Julia's `<:` where it says yes; otherwise each of `x`'s pieces, one level
# down, checked the same way. Julia's `<:` is right on the pieces that are left.
function issub_split(x, y, k = widest(y) + 1)
    x <: y && return true
    splittable(x, k) || return false
    all(p -> issub_split(p, y, k), pieces1(x, k))
end

# The longest tuple in `y`, so that splitting below it, and one past, decides.
widest(y) = y isa Union ? maximum(widest, Base.uniontypes(y); init = 0) :
    istuple(y) ? max(length(y.parameters), maximum(widest, Any[p isa Core.TypeofVararg ? p.T : p for p in y.parameters]; init = 0)) :
    y isa Core.TypeEq ? widest(y.parameters[1]) : 0
