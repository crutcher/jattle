# Set inclusion on types without variables: Stage A's decision (`types/specs/Atoms.antt`, `Fast.antt`) in
# Julia, extended with applied types, whose parameters are compared by `==` (inclusion both ways). It is
# what Verne answers today for closed types, where rc1 answers by its search (bugs 540, 579 and 598).
# model.jl includes it: the switch `:closed_search` off sends variable-free queries here.

# No `where` and no variable anywhere in `t`.
function var_free(t)
    t isa Union && return var_free(t.a) && var_free(t.b)
    t isa DataType && return !has_free(t) && all(var_free, t.parameters)
    t isa UnionAll || t isa TypeVar ? false : is_vararg(t) ? var_free(va_T(t)) && var_free(va_N(t)) :
        is_some_Type(t) ? var_free(tparam(t)) : true
end

const ATOM_CAP = 50_000
# A tuple of atoms, with `rest` for a Vararg's long piece: any number of further elements of that type.
struct TupleAtom
    elems::Vector{Any}
    rest::Any
end
# A type object of kind `kind` equal to `t`; `only`: that one object (`TypeEgal`).
struct TypeAtom
    kind::DataType
    t::Any
    only::Bool
end

# The fixed elements, and the element type of the tail; a tail of `Union{}` adds no tuple.
split_tail(ps) = isempty(ps) || !is_vararg(ps[end]) ? (collect(Any, ps), nothing) :
    (Any[ps[i] for i in 1:length(ps)-1], va_T(ps[end]) === Union{} ? nothing : va_T(ps[end]))
function longest(t)          # the longest list of fixed elements in `t`
    t isa Union && return max(longest(t.a), longest(t.b))
    is_tuple_type(t) || return 0
    fixed, tail = split_tail(t.parameters)
    maximum(longest, fixed; init = max(length(fixed), tail === nothing ? 0 : longest(tail)))
end
function atoms(t, n::Int)
    t isa Union && return Any[atoms(t.a, n); atoms(t.b, n)]
    if is_typeeq(t)
        out = Any[]
        for b in KIND_BITS
            typeeq_kind_mask(tparam(t)) & b != 0 && push!(out, TypeAtom(kind_datatype(b), tparam(t), false))
        end
        return out
    end
    is_typeegal(t) && return Any[TypeAtom(typeof(tparam(t)), tparam(t), true)]
    is_tuple_type(t) || return Any[t]
    fixed, tail = split_tail(t.parameters)
    lists = Vector{Any}[Any[]]
    for p in fixed
        lists = products(lists, atoms(p, n))
    end
    tail === nothing && return Any[TupleAtom(l, nothing) for l in lists]
    out = Any[]
    tails = atoms(tail, n)
    for _ in length(fixed):n-1        # each length below the bound, then the long piece
        for l in lists; push!(out, TupleAtom(l, nothing)); end
        lists = products(lists, tails)
    end
    for l in lists; push!(out, TupleAtom(l, tail)); end
    out
end
function products(lists, as)
    length(lists) * length(as) > ATOM_CAP && throw(Unsupported("atoms"))
    Vector{Any}[Any[l; Any[a]] for l in lists for a in as]
end

function covered(a, y)
    y === Any && return true
    y isa Union && return covered(a, y.a) || covered(a, y.b)
    if a isa TupleAtom
        is_tuple_type(y) || return false
        fixed, tail = split_tail(y.parameters)
        n = length(a.elems)
        (tail === nothing ? n == length(fixed) && a.rest === nothing : n >= length(fixed)) || return false
        for i in 1:n
            covered(a.elems[i], i <= length(fixed) ? fixed[i] : tail) || return false
        end
        return a.rest === nothing || included(a.rest, tail)
    elseif a isa TypeAtom
        is_typeegal(y) && return a.kind === Core.TypeofBottom ? tparam(y) === Union{} : a.only && a.t === tparam(y)
        is_typeeq(y) && return same_type(a.t, tparam(y))
        return y isa DataType && below(a.kind, y)
    end
    is_some_Type(y) && return a === Core.TypeofBottom && tparam(y) === Union{}
    y isa DataType && !is_tuple_type(y) && below(a, y)
end
# a declared type under another: its supertype chain reaches `y`'s name with `==` parameters
function below(a::DataType, y::DataType)
    while a !== Any
        a.name === y.name && return length(a.parameters) == length(y.parameters) && all(((p, q),) -> same_param(p, q), zip(a.parameters, y.parameters))
        a = supertype(a)
    end
    false
end
same_param(p, q) = egal(p, q) || (istype(p) && istype(q) && same_type(p, q))
# (A parameter that holds a `where` is outside this fragment: ask the search.)
same_type(p, q) = var_free(p) && var_free(q) ? included(p, q) && included(q, p) : query(p, q) && query(q, p)

function included(x, y)
    (y === Any || x === Union{} || egal(x, y)) && return true
    x isa Union && return included(x.a, y) && included(x.b, y)
    if is_tuple_type(x)
        if is_tuple_type(y)       # element by element: a product is inside a product
            fx, tx = split_tail(x.parameters); fy, ty = split_tail(y.parameters)
            nx, ny = length(fx), length(fy)
            (ty === nothing ? tx === nothing && nx == ny : nx >= ny) || return false
            for i in 1:nx
                included(fx[i], i <= ny ? fy[i] : ty) || return false
            end
            return tx === nothing || included(tx, ty)
        elseif y isa Union
            included(x, y.a) || included(x, y.b) || return cover_all(x, y)
            return true
        end
        return false
    end
    is_some_Type(x) ? cover_all(x, y) : covered(x, y)
end
function cover_all(x, y)
    for a in atoms(x, 1 + max(longest(x), longest(y)))
        covered(a, y) || return false
    end
    true
end
