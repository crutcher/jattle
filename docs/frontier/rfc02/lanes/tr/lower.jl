# From typed operations to the engine's: all numbers are 64 bits in a cell, small ones with zeros above.
module Lower
using ..Graph
import ..Graph: Unit, Loop, Item, Cube, GiveUp, giveup, uty

struct P
    op::Symbol
    args::Vector{Int}
    imm::Any
    bool::Bool
    scope::Int
end
Base.:(==)(a::P, b::P) = a.op === b.op && a.args == b.args && a.imm === b.imm && a.bool == b.bool && a.scope == b.scope
Base.hash(a::P, h::UInt) = hash(a.op, hash(a.args, hash(a.imm, hash(a.bool, hash(a.scope, h)))))

mutable struct PLoop
    id::Int
    parent::Int
    guard::Cube
    init::Vector{Int}
    next::Vector{Int}
    phi::Vector{Int}
    items::Vector{Item}
    exits::Int
    writes::Set{Int}
    simd::Bool
    before::Dict{Int,Int}
    calls::Vector{Any}
    ret::Vector{Int}
end

mutable struct Prog
    u::Unit
    n::Vector{P}
    seen::Dict{P,Int}
    map::Dict{Int,Int}
    loops::Dict{Int,PLoop}
    top::Int                       # the outermost loop
    outs::Vector{Int}              # what the code after the loop needs
    never::Set{Int}                # loops that are never entered
    same::Dict{Int,Int}            # loop values that always equal another
end
Prog(u, n, seen, map, loops, top, outs, same=Dict{Int,Int}()) = Prog(u, n, seen, map, loops, top, outs, Set{Int}(), same)

put(p::Prog, x::P) = get!(p.seen, x) do; push!(p.n, x); length(p.n); end
num(p, x::UInt64) = put(p, P(:const, Int[], x, false, 0))
bool(p, x::Bool) = put(p, P(:const, Int[], UInt64(x), true, 0))
isconst(p, i) = p.n[i].op === :const
cval(p, i) = p.n[i].imm::UInt64

fold1(op, x, y) = op === :add ? x + y : op === :sub ? x - y : op === :mul ? x * y : op === :and ? x & y : op === :or ? x | y : op === :xor ? xor(x, y) :
    op === :shl ? x << y : op === :lshr ? x >> y : op === :ashr ? (reinterpret(Int64, x) >> min(y, 63)) % UInt64 : nothing

function deepest(p, args)
    s = 0; d = 0
    for a in args
        t = p.n[a].scope; t == s && continue
        e = Graph.loopdepth(p.u, t); e > d && ((s, d) = (t, e))
    end
    s
end
# Two numbers are less, equal, greater or unordered (bits 1, 2, 4, 8). A comparison holds for some of the four, so `and`, `or` and `not` of
# comparisons of the same two numbers are again one comparison, or the opposite of one.
const HOLDS = Dict(:lt => 1, :le => 3, :eq => 2, :ne => 13)
"(kind, a, b, when it holds) for a comparison of floats or its opposite; `b == 0` if it only asks whether `a` is a NaN."
function compares(p, i)
    x = p.n[i]; neg = x.op === :bnot; neg && (x = p.n[x.args[1]]); s = string(x.op)
    length(s) == 3 && s[1] in "fh" && haskey(HOLDS, Symbol(s[2:3])) || return nothing
    a, b = x.args; m = HOLDS[Symbol(s[2:3])]
    if a == b; m = m & 10; m = m == 2 ? 7 : m == 8 ? 8 : return nothing; return (s[1], a, 0, neg ? 15 - m : m); end
    if isconst(p, a) && !isconst(p, b) || isconst(p, a) == isconst(p, b) && a > b; a, b = b, a; m = m & 10 | (m & 1) << 2 | (m & 4) >> 2; end
    (s[1], a, b, neg ? 15 - m : m)
end
isnumber(p, k, i) = isconst(p, i) && (k == 'f' ? !isnan(reinterpret(Float64, cval(p, i))) : !isnan(reinterpret(Float32, cval(p, i) % UInt32)))
function combined(p, op, i, j)
    x = compares(p, i); x === nothing && return nothing; y = compares(p, j); y === nothing && return nothing
    x[1] == y[1] && x[2] == y[2] || return nothing
    (k, a, b, m) = x; (_, _, c, n) = y
    if b != c && b != 0 && c != 0 && isnumber(p, k, b) && isnumber(p, k, c)
        # Two different numbers b < c cut the line in six: below b, b, between, c, above c, NaN (bits 1 to 32).
        u, v = number(p, k, b), number(p, k, c); u == v && return nothing
        u < v || ((b, c, m, n, u, v) = (c, b, n, m, v, u))
        low(q) = q & 3 | (q & 4 == 0 ? 0 : 28) | (q & 8) << 2; high(q) = (q & 1 == 0 ? 0 : 7) | (q & 2) << 2 | (q & 4) << 2 | (q & 8) << 2
        z = op === :band ? low(m) & high(n) : low(m) | high(n); care = (v == Inf ? 47 : 63) & (u == -Inf ? 62 : 63)
        z & care == 0 && return bool(p, false); z & care == care && return bool(p, true)
        for (d, side) in ((b, low), (c, high)), q in 1:14; (side(q) ⊻ z) & care == 0 && (r = literal(p, k, a, d, q); r === nothing || return r); end
        return nothing
    end
    b == c || b == 0 && isnumber(p, k, c) || c == 0 && isnumber(p, k, b) || return nothing
    b = max(b, c); m = op === :band ? m & n : m | n
    m == 0 && return bool(p, false); m == 15 && return bool(p, true)
    literal(p, k, a, b, m)
end
number(p, k, i) = k == 'f' ? reinterpret(Float64, cval(p, i)) : Float64(reinterpret(Float32, cval(p, i) % UInt32))
"The comparison of `a` and `b` that holds for these of the four cases, or `nothing`."
function literal(p, k, a, b, m)
    cmp(o, u, v) = put(p, P(Symbol(k, o), [u, v], nothing, true, deepest(p, [u, v]))); non(u) = put(p, P(:bnot, [u], nothing, true, p.n[u].scope))
    b == 0 && return m == 8 ? cmp(:ne, a, a) : m == 7 ? cmp(:eq, a, a) : nothing
    m == 1 ? cmp(:lt, a, b) : m == 3 ? cmp(:le, a, b) : m == 2 ? cmp(:eq, a, b) : m == 13 ? cmp(:ne, a, b) : m == 4 ? cmp(:lt, b, a) : m == 6 ? cmp(:le, b, a) :
        m == 14 ? non(cmp(:lt, a, b)) : m == 12 ? non(cmp(:le, a, b)) : m == 11 ? non(cmp(:lt, b, a)) : m == 9 ? non(cmp(:le, b, a)) : m == 8 && isnumber(p, k, b) ? cmp(:ne, a, a) : m == 7 && isnumber(p, k, b) ? cmp(:eq, a, a) : nothing
end
"The same, looking also one step into `a & (b & c)`."
function joined(p, op, i, j)
    r = combined(p, op, i, j); r === nothing || return r
    for (u, v) in ((i, j), (j, i)); x = p.n[u]; x.op === op || continue
        for (s, t) in ((x.args[1], x.args[2]), (x.args[2], x.args[1])); r = combined(p, op, s, v); r === nothing || return mk(p, op, [t, r], true); end
    end
    nothing
end

function mk(p, op::Symbol, args::Vector{Int}, isbool=false, imm=nothing)
    if length(args) == 2 && !isbool && all(a -> isconst(p, a), args)
        x = fold1(op, cval(p, args[1]), cval(p, args[2])); x === nothing || return num(p, x)
    end
    if length(args) == 2 && !isbool && isconst(p, args[2])
        c = cval(p, args[2]); a = p.n[args[1]]
        op in (:add, :or, :xor, :shl, :lshr, :ashr) && c == 0 && return args[1]
        op === :and && c == typemax(UInt64) && return args[1]
        op === :and && c == 0 && return args[2]
        # A mask over a mask, or over something that is narrow already
        if op === :and
            a.op === :and && isconst(p, a.args[2]) && return mk(p, :and, [a.args[1], num(p, c & cval(p, a.args[2]))])
            width(p, args[1]) <= 64 - leading_zeros(c) && count_ones(c + 1) <= 1 && return args[1]
        end
        op === :add && a.op === :add && isconst(p, a.args[2]) && return mk(p, :add, [a.args[1], num(p, c + cval(p, a.args[2]))])
        op === :mul && c == 1 && return args[1]
        op === :mul && count_ones(c) == 1 && return mk(p, :shl, [args[1], num(p, UInt64(trailing_zeros(c)))])
    end
    if op in (:and, :or) && args[1] == args[2]; return args[1]; end
    if op === :select
        c, a, b = args; a == b && return a
        isconst(p, c) && return cval(p, c) == 1 ? a : b
        p.n[c].op === :bnot && return mk(p, :select, [p.n[c].args[1], b, a])
    end
    if op === :b2i       # a Bool in memory is 0 or 1 already
        a = p.n[args[1]]; a.op === :ne && isconst(p, a.args[2]) && cval(p, a.args[2]) == 0 && width(p, a.args[1]) <= 1 && return a.args[1]
    end
    if op in (:band, :bor)
        one = op === :band; a, b = args
        isconst(p, a) && return (cval(p, a) == 1) == one ? b : a
        isconst(p, b) && return (cval(p, b) == 1) == one ? a : b
        a == b && return a
        haskey(ENV, "NOJOIN") || (r = joined(p, op, a, b); r === nothing || return r)
        a > b && (args = [b, a])
    elseif op === :bnot
        isconst(p, args[1]) && return bool(p, cval(p, args[1]) == 0)
        p.n[args[1]].op === :bnot && return p.n[args[1]].args[1]
    end
    put(p, P(op, args, imm, isbool, deepest(p, args)))
end
"How many low bits can be set."
function width(p, i)
    x = p.n[i]
    x.op === :const ? 64 - leading_zeros(x.imm) : x.op === :load ? (p.u.arrs[x.imm[1]].T === Bool ? 1 : 8 * x.imm[5]) : x.op === :b2i ? 1 : x.op === :and ? min(width(p, x.args[1]), width(p, x.args[2])) :
        x.op === :lshr && isconst(p, x.args[2]) ? max(0, 64 - Int(min(cval(p, x.args[2]), 64))) : x.op in (:ctpop, :ctlz, :cttz) ? 7 : 64
end

bitsof(T) = 8 * sizeof(T)
raw(x::Bool) = UInt64(x)
raw(x) = UInt64(reinterpret(uty(typeof(x)), x))
z(p, T, x) = bitsof(T) == 64 ? x : mk(p, :and, [x, num(p, (UInt64(1) << bitsof(T)) - 1)])
function sx(p, T, x)
    w = 64 - bitsof(T); w == 0 && return x
    mk(p, :ashr, [mk(p, :shl, [x, num(p, UInt64(w))]), num(p, UInt64(w))])
end

const FLOATS = Dict(:add_float => :add, :sub_float => :sub, :mul_float => :mul, :div_float => :div, :neg_float => :neg, :abs_float => :abs, :sqrt_llvm => :sqrt, :fma_float => :ma,
    :floor_llvm => :floor, :ceil_llvm => :ceil, :trunc_llvm => :trunc, :rint_llvm => :rint, :min_float => :min, :max_float => :max, :copysign_float => :copysign,
    :eq_float => :eq, :ne_float => :ne, :lt_float => :lt, :le_float => :le)
fl(T, s) = Symbol(T === Float64 ? "f" : T === Float32 ? "h" : giveup("numbers of type $T"), s)

function lower(p::Prog, i::Int)
    haskey(p.map, i) && return p.map[i]
    haskey(p.same, i) && return p.map[i] = lower(p, p.same[i])
    n = p.u.nodes[i]; op = n.op; T = n.ty
    A = isempty(n.args) ? T : p.u.nodes[n.args[1]].ty
    if op === :out && n.imm in p.never || op === :which && n.imm[1] in p.never; return p.map[i] = T === Bool ? bool(p, false) : num(p, UInt64(0)); end
    r = if op === :const; T === Bool ? bool(p, n.imm) : num(p, raw(n.imm))
    elseif op in (:input, :dim, :which); put(p, P(op, Int[], n.imm, T === Bool, n.scope))
    elseif op === :callres; put(p, P(:callres, Int[], n.imm, false, n.scope))
    elseif op === :phi; put(p, P(:phi, Int[], n.imm, T === Bool, n.scope))
    elseif op === :out; put(p, P(:out, [lower(p, n.args[1])], n.imm, T === Bool, n.scope))
    elseif op === :load
        x = put(p, P(:load, [lower(p, n.args[1])], (n.imm..., sizeof(T)), false, n.scope))
        T === Bool ? mk(p, :ne, [x, num(p, UInt64(0))], true) : x
    elseif op === :result; put(p, P(:result, Int[lower(p, a) for a in n.args], n.imm, T === Bool, n.scope))
    else
        a = Int[lower(p, x) for x in n.args]
        lowerop(p, op, T, A, a, n)
    end
    p.map[i] = r
end

function lowerop(p, op, T, A, a, n)
    c0 = num(p, UInt64(0))
    if op in (:add_int, :sub_int, :mul_int); return z(p, T, mk(p, op === :add_int ? :add : op === :sub_int ? :sub : :mul, a))
    elseif op in (:and_int, :or_int, :xor_int); return mk(p, op === :and_int ? :and : op === :or_int ? :or : :xor, a)
    elseif op === :neg_int; return z(p, T, mk(p, :sub, [c0, a[1]]))
    elseif op === :shl_int; return z(p, T, mk(p, :shl, a))
    elseif op === :lshr_int; return mk(p, :lshr, a)
    elseif op === :ashr_int; return z(p, T, mk(p, :ashr, [sx(p, T, a[1]), a[2]]))
    elseif op === :ctpop_int; return mk(p, :ctpop, a)
    elseif op === :ctlz_int; x = mk(p, :ctlz, a); w = 64 - bitsof(T); return w == 0 ? x : mk(p, :sub, [x, num(p, UInt64(w))])
    elseif op === :cttz_int; return mk(p, :cttz, [bitsof(T) == 64 ? a[1] : mk(p, :or, [a[1], num(p, UInt64(1) << bitsof(T))])])
    elseif op in (:bswap_int, :bitreverse_int); x = mk(p, op === :bswap_int ? :bswap : :bitrev, a); w = 64 - bitsof(T); return w == 0 ? x : mk(p, :lshr, [x, num(p, UInt64(w))])
    elseif op === :flipsign_int; return mk(p, :select, [mk(p, :slt, [sx(p, T, a[2]), c0], true), z(p, T, mk(p, :sub, [c0, a[1]])), a[1]])
    elseif op in (:eq_int, :ne_int) && A !== Bool; return mk(p, op === :eq_int ? :eq : :ne, a, true)
    elseif op in (:eq_int, :ne_int); x = mk(p, :bxor, a, true); return op === :ne_int ? x : mk(p, :bnot, [x], true)
    elseif op in (:slt_int, :sle_int); return mk(p, op === :slt_int ? :slt : :sle, [sx(p, A, a[1]), sx(p, A, a[2])], true)
    elseif op in (:ult_int, :ule_int); return mk(p, op === :ult_int ? :ult : :ule, a, true)
    elseif op in (:sdiv_int, :srem_int); return z(p, T, mk(p, op === :sdiv_int ? :sdiv : :srem, [sx(p, T, a[1]), sx(p, T, a[2])]))
    elseif op in (:udiv_int, :urem_int); return mk(p, op === :udiv_int ? :udiv : :urem, a)
    elseif op === :fpiseq
        nan(x) = mk(p, fl(A, :ne), [x, x], true)
        return mk(p, :bor, [mk(p, :eq, a, true), mk(p, :band, [nan(a[1]), nan(a[2])], true)], true)
    elseif op === :muladd_float
        # Julia leaves open whether this is one rounding or two. LLVM fuses it, unless the same product, up to its sign, is also wanted elsewhere.
        bare = products(p.u, n.args[1:2], T) > 1
        bare || return mk(p, fl(A, :ma), a)
        return mk(p, fl(A, :add), [mk(p, fl(A, :mul), a[1:2]), a[3]])
    elseif haskey(FLOATS, op); b = T === Bool; return mk(p, fl(A, FLOATS[op]), a, b)
    elseif op === :zext_int; return A === Bool ? mk(p, :b2i, a) : a[1]
    elseif op === :sext_int; return z(p, T, sx(p, A, a[1]))
    elseif op === :trunc_int; return T === Bool ? mk(p, :ne, [mk(p, :and, [a[1], num(p, UInt64(1))]), c0], true) : z(p, T, a[1])
    elseif op === :bitcast
        T === Bool && return A === Bool ? a[1] : mk(p, :ne, [a[1], c0], true)
        return A === Bool ? mk(p, :b2i, a) : a[1]
    elseif op in (:sitofp, :uitofp)
        x = A === Bool ? mk(p, :b2i, a) : op === :sitofp ? sx(p, A, a[1]) : a[1]
        return mk(p, Symbol(op === :sitofp ? "sitof" : "uitof", T === Float64 ? "p" : T === Float32 ? "h" : giveup("numbers of type $T")), [x])
    elseif op in (:fptosi, :fptoui); return z(p, T, mk(p, Symbol(A === Float64 ? "f" : "h", op === :fptosi ? "ptosi" : "ptoui"), a))
    elseif op === :fpext; return A === Float32 && T === Float64 ? mk(p, :fpext, a) : giveup("$A to $T")
    elseif op === :fptrunc; return A === Float64 && T === Float32 ? mk(p, :fptrunc, a) : giveup("$A to $T")
    elseif op === :select
        T === Bool || return mk(p, :select, a)
        return mk(p, :bor, [mk(p, :band, [a[1], a[2]], true), mk(p, :band, [mk(p, :bnot, [a[1]], true), a[3]], true)], true)
    elseif op === :and; return mk(p, :band, a, true)
    elseif op === :or; return mk(p, :bor, a, true)
    elseif op === :xor; return mk(p, :bxor, a, true)
    elseif op === :not; return mk(p, :bnot, a, true)
    elseif startswith(string(op), "over_")
        s = string(op)[6:end]                    # sadd_int and so on
        signed = s[1] == 's'; o = Symbol(s[2:4])
        bitsof(A) == 64 && return mk(p, Symbol(s[1:4], "_o"), a, true)
        !signed && o === :sub && return mk(p, :ult, a, true)
        r = mk(p, o, signed ? [sx(p, A, x) for x in a] : a)
        return mk(p, :ne, [signed ? sx(p, A, r) : z(p, A, r), r], true)
    end
    giveup("the operation $op on $T")
end

"How many operations of the unit want this product, up to its sign: as a number of its own, or in a `muladd`."
function products(u, pair, T)
    un(i) = (x = u.nodes[i]; x.op === :neg_float ? un(x.args[1]) : i); key = minmax(un(pair[1]), un(pair[2]))
    table = get!(PRODUCTS, u) do; Dict{Any,Int}(); end
    if get(table, :nodes, 0) != length(u.nodes)
        empty!(table); table[:nodes] = length(u.nodes)
        for n in u.nodes; n.op in (:mul_float, :muladd_float) && (k = (minmax(un(n.args[1]), un(n.args[2])), n.ty); table[k] = get(table, k, 0) + 1); end
    end
    get(table, (key, T), 0)
end
const PRODUCTS = IdDict{Any,Dict{Any,Int}}()

cube(p, c::Cube) = Cube([(lower(p, l[1]), l[2]) for l in c])
"A guard after lowering: constants are gone; `nothing` if it never holds."
function guard(p, c::Cube)
    out = Tuple{Int,Bool}[]
    for (i, want) in c
        j = lower(p, i)
        while p.n[j].op === :bnot; j = p.n[j].args[1]; want = !want; end
        if isconst(p, j); (cval(p, j) == 1) == want || return nothing; continue; end
        (j, want) in out || push!(out, (j, want))
    end
    again = true
    while again
        again = false
        for i in 1:length(out), j in i+1:length(out)
            both = [w ? n : mk(p, :bnot, [n], true) for (n, w) in (out[i], out[j])]
            r = combined(p, :band, both...); r === nothing && continue
            deleteat!(out, (i, j)); want = true
            while p.n[r].op === :bnot; r = p.n[r].args[1]; want = !want; end
            if isconst(p, r); (cval(p, r) == 1) == want || return nothing; else (r, want) in out || push!(out, (r, want)); end
            again = true; break
        end
    end
    sort!(out)
end

"""
Loop values that are always equal: same start, and the same next value if they were equal before. All are first taken to be equal, and parted until
nothing changes. Gives for each such value the first that equals it.
"""
function equals(u)
    rep = Dict{Int,Int}(); loops = [L for L in u.loops if isempty(L.calls) && length(L.next) == length(L.phi)]; canon = zeros(Int, length(u.nodes)); first_ = true
    while true
        num = Dict{Any,Int}()
        for (i, n) in enumerate(u.nodes)
            canon[i] = n.op === :phi ? get(rep, i, i) : get!(num, (n.op, Int[canon[a] for a in n.args], n.imm, n.ty, n.scope), i)
        end
        new = Dict{Int,Int}()
        for L in loops
            heads = Dict{Any,Int}()
            for (k, f) in enumerate(L.phi)
                (f == 0 || L.init[k] == 0 || L.next[k] == 0) && continue
                h = get!(heads, (u.nodes[f].ty, canon[L.init[k]], first_ ? 0 : get(rep, f, f), first_ ? 0 : canon[L.next[k]]), f); h == f || (new[f] = h)
            end
        end
        !first_ && new == rep && return rep
        rep = new; first_ = false
    end
end
function program(u::Unit, top::Int, outs::Vector{Int}, assume=())
    p = Prog(u, P[], Dict{P,Int}(), Dict{Int,Int}(), Dict{Int,PLoop}(), top, Int[], equals(u))
    for (i, x) in assume; p.map[i] = bool(p, x); end
    lowerloop!(p, top)
    p.outs = [lower(p, o) for o in outs]
    p
end
function lowerloop!(p, id)
    L = p.u.loops[id]; items = Item[]
    L.simd && any(i -> i != 0 && p.u.nodes[i].ty in (Float32, Float64), L.phi) && giveup("a sum of floats under `@simd`: Julia leaves its order open")
    x = PLoop(id, L.parent, Cube(), Int[lower(p, i) for i in L.init], Int[], Int[haskey(p.same, i) ? put(p, P(:phi, Int[], p.u.nodes[i].imm, p.u.nodes[i].ty === Bool, p.u.nodes[i].scope)) : lower(p, i) for i in L.phi], items, L.exits, L.writes, L.simd, L.before, Any[], Int[])
    p.loops[id] = x
    done = Set{Any}()
    for it in L.items
        g = guard(p, it.guard)
        if g === nothing; it.kind === :loop && push!(p.never, it.what); continue; end
        if it.kind in (:fail, :giveup)
            # The same test a second time in a turn finds nothing new.
            g in done && continue; push!(done, g)
        end
        what = it.what
        if it.kind === :store
            what = (what[1], lower(p, what[2]), [(b, storable(p, v), sizeof(u_ty(p, v))) for (b, v) in what[3]], Base.aligned_sizeof(p.u.arrs[what[1]].T), what[4][2])
        elseif it.kind === :loop
            lowerloop!(p, what); p.loops[what].guard = g
        end
        push!(items, Item(it.kind, g, what, it.seq))
    end
    isempty(L.calls) && !any(it -> it.kind in (:leave, :fail, :giveup), items) && giveup("a loop with no way out")
    merge!(p, items)
    x.next = Int[lower(p, i) for i in L.next]
    for (j, (c, a)) in enumerate(L.calls); g = guard(p, c); g === nothing || push!(x.calls, (g, Int[lower(p, i) for i in a], j)); end
    x.ret = Int[lower(p, i) for i in L.ret]
    x
end
"Two stores to one place from the two sides of a branch are one store of a choice, if nothing between them can end the first side's turn."
function merge!(p, items)
    j = 1
    while j <= length(items)
        b = items[j]; hit = 0
        b.kind === :store && for i in j-1:-1:1
            a = items[i]
            if a.kind === :store
                a.what[1] == b.what[1] && a.what[2] == b.what[2] && a.what[4:5] == b.what[4:5] && [(v[1], v[3]) for v in a.what[3]] == [(v[1], v[3]) for v in b.what[3]] || break
                d = setdiff(a.guard, b.guard); e = setdiff(b.guard, a.guard)
                length(d) == 1 && length(e) == 1 && d[1] == (e[1][1], !e[1][2]) && all(k -> (d[1][1], !d[1][2]) in items[k].guard, i+1:j-1) || break
                vs = [(x[1], mk(p, :select, [d[1][1], (d[1][2] ? x : y)[2], (d[1][2] ? y : x)[2]]), x[3]) for (x, y) in zip(a.what[3], b.what[3])]
                items[j] = Item(:store, setdiff(a.guard, d), (a.what[1:2]..., vs, a.what[4:5]...), b.seq); hit = i; break
            end
        end
        hit == 0 ? (j += 1) : deleteat!(items, hit)
    end
end
"The conditions that a loop asks but doesn't change."
function fixed(u::Unit, top::Int)
    seen = Set{Int}(); found = Int[]
    function go(i)
        i in seen && return; push!(seen, i); n = u.nodes[i]
        if n.scope == 0; n.ty === Bool && n.op !== :const && push!(found, i); return; end
        foreach(go, n.args); if n.op === :phi; L = u.loops[n.imm[1]]; go(L.init[n.imm[2]]); go(L.next[n.imm[2]]); end
    end
    function visit(l)
        L = u.loops[l]; foreach(go, L.init); foreach(go, L.next)
        for it in L.items; foreach(q -> go(q[1]), it.guard); it.kind === :store && (go(it.what[2]); foreach(v -> go(v[2]), it.what[3])); it.kind === :loop && visit(it.what); end
    end
    visit(top); sort(found)
end
u_ty(p, v) = p.u.nodes[v].ty
storable(p, v) = (x = lower(p, v); p.n[x].bool ? mk(p, :b2i, [x]) : x)

inside(p, s, l) = (while s != 0 && s != l; s = p.u.loops[s].parent; end; s == l)
end
