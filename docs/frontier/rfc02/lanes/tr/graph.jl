# From Julia's optimized typed code to a graph of pure operations, with the loops' events in order.
#
# Branches become conditions: each block of the code has a guard, and a merge of values becomes a `select`.
# What a turn does to the outside is an item with a guard, in Julia's order: Fail, Leave, Store, or an inner loop.
module Graph
const CC = Core.Compiler
const I = Core.Intrinsics

struct GiveUp <: Exception; why::String; end
giveup(why) = throw(GiveUp(why))

# ---------------------------------------------------------------- nodes
# `scope` is the innermost loop whose turn the value depends on; 0 is outside all loops.
struct Node
    op::Symbol
    args::Vector{Int}
    imm::Any
    ty::DataType
    scope::Int
end
Base.:(==)(a::Node, b::Node) = a.op === b.op && a.args == b.args && a.imm === b.imm && a.ty === b.ty && a.scope == b.scope
Base.hash(a::Node, h::UInt) = hash(a.op, hash(a.args, hash(a.imm, hash(a.ty, hash(a.scope, h)))))

abstract type Val end
struct Sc <: Val; id::Int; end                       # one number
struct Agg <: Val; T::DataType; parts::Vector{Val}; end   # a tuple or an immutable struct, in parts
struct Arr <: Val; id::Int; end                      # an array, by its number in the unit
struct ARef <: Val; arr::Int; off::Int; end          # a place in an array: node of the offset, counted from 0
struct Obj <: Val; x::Any; end                       # something known now: a type, a function, a string, `nothing`
struct Undef <: Val; end
struct Poison <: Val; why::String; end               # nothing that we can compute; using it gives up

const Lit = Tuple{Int,Bool}
const Cube = Vector{Lit}                             # a conjunction of conditions, sorted

struct Item
    kind::Symbol            # :fail :giveup :leave :store :loop
    guard::Cube
    what::Any               # fail: exception's name; leave: exit's number; store: (arr, idx, [(byte, node)]); loop: its number
    seq::Int
end

mutable struct Loop
    id::Int
    parent::Int
    guard::Cube
    tys::Vector{DataType}
    init::Vector{Int}
    next::Vector{Int}
    phi::Vector{Int}
    items::Vector{Item}
    exits::Int              # how many ways out
    writes::Set{Int}        # arrays written in it, also in its inner loops
    simd::Bool
    before::Dict{Int,Int}   # for each array that it writes: the version of the memory that it starts from
    calls::Vector{Any}      # of a recursion, whose turns are calls: (guard, arguments) of each place where it calls itself
    ret::Vector{Int}        # and what a call answers
end
Loop(id, parent, guard, tys, init, next, phi, items, exits, writes, simd, before) = Loop(id, parent, guard, tys, init, next, phi, items, exits, writes, simd, before, Any[], Int[])

struct ArrInfo
    T::DataType             # element
    nd::Int
    val::Any                # the constant table, or `nothing` for an array that comes from outside
    name::String
end

mutable struct Unit
    nodes::Vector{Node}
    seen::Dict{Node,Int}
    loops::Vector{Loop}
    arrs::Vector{ArrInfo}
    arrof::Dict{Any,Int}
    cur::Vector{Int}                 # the loops around the place that is being read
    items::Vector{Vector{Item}}      # their items
    seq::Int
    memv::Dict{Tuple{Int,Int},Int}   # (loop, array): how often the memory changed within this turn
    writes::Dict{Any,Set{Int}}       # what an earlier pass over a loop found
    fixed::Dict{Any,Any}
    depth::Int
    stack::Vector{Any}
    recs::Vector{Any}                # recursive functions
    recof::Dict{Any,Int}
    inrec::Int
end
Unit() = Unit(Node[], Dict{Node,Int}(), Loop[], ArrInfo[], Dict{Any,Int}(), Int[], [Item[]], 0, Dict(), Dict(), Dict(), 0, Any[], Any[], Dict(), 0)

"The unsigned integer of the same size."
uty(T) = (s = sizeof(T); s == 8 ? UInt64 : s == 4 ? UInt32 : s == 2 ? UInt16 : UInt8)
const Num = Union{Bool,Int8,Int16,Int32,Int64,UInt8,UInt16,UInt32,UInt64,Float32,Float64,Char}
isnum(T) = T isa DataType && isprimitivetype(T) && sizeof(T) <= 8 && !(T <: Ptr) && T !== Float16

curloop(u) = isempty(u.cur) ? 0 : u.cur[end]
loopdepth(u, l) = (d = 0; while l != 0; d += 1; l = u.loops[l].parent; end; d)

function deepest(u, args)
    s = 0; d = 0
    for a in args
        t = u.nodes[a].scope
        t == s && continue
        e = loopdepth(u, t)
        if e > d; s = t; d = e; end
    end
    s
end

function push(u, n::Node)
    get!(u.seen, n) do; push!(u.nodes, n); length(u.nodes); end
end
konst(u, x) = push(u, Node(:const, Int[], x, typeof(x), 0))
isconst(u, i) = u.nodes[i].op === :const
cval(u, i) = u.nodes[i].imm
isval(u, i, x) = isconst(u, i) && cval(u, i) === x

const COMM = Set([:add_int, :mul_int, :and_int, :or_int, :xor_int, :eq_int, :ne_int, :add_float, :mul_float, :eq_float, :ne_float])
const INTR = Dict{Symbol,Any}(n => getfield(I, n) for n in names(I; all=true) if getfield(I, n) isa Core.IntrinsicFunction)

"x + c and x + d: how far apart, if that is known."
function apart(u, a, b)
    base(i) = (n = u.nodes[i]; n.op === :add_int && isconst(u, n.args[2]) ? (n.args[1], cval(u, n.args[2])) : (i, 0))
    (x, c), (y, d) = base(a), base(b); x == y ? c - d : nothing
end
"Makes a node, after the simplifications that keep every bit."
function mk(u, op::Symbol, ty::DataType, args::Vector{Int}, imm=nothing)
    n = u.nodes
    if op in COMM && isconst(u, args[1]) && !isconst(u, args[2]); args = [args[2], args[1]]; end
    if op === :select
        c, a, b = args
        a == b && return a
        isconst(u, c) && return cval(u, c) ? a : b
        n[c].op === :not && return mk(u, :select, ty, [n[c].args[1], b, a])
        if ty === Bool
            isval(u, a, true) && isval(u, b, false) && return c
            isval(u, a, false) && isval(u, b, true) && return mk(u, :not, Bool, [c])
            isval(u, a, true) && return mk(u, :or, Bool, [c, b])
            isval(u, a, false) && return mk(u, :and, Bool, [mk(u, :not, Bool, [c]), b])
            isval(u, b, false) && return mk(u, :and, Bool, [c, a])
            isval(u, b, true) && return mk(u, :or, Bool, [mk(u, :not, Bool, [c]), a])
        end
        n[b].op === :select && n[b].args[1] == c && return mk(u, :select, ty, [c, a, n[b].args[3]])
        n[a].op === :select && n[a].args[1] == c && return mk(u, :select, ty, [c, n[a].args[2], b])
    elseif op === :not
        a = args[1]
        isconst(u, a) && return konst(u, !cval(u, a))
        n[a].op === :not && return n[a].args[1]
        if n[a].op === :eq_int; return mk(u, :ne_int, Bool, n[a].args); elseif n[a].op === :ne_int; return mk(u, :eq_int, Bool, n[a].args); end
        if n[a].op === :slt_int; return mk(u, :sle_int, Bool, reverse(n[a].args)); elseif n[a].op === :sle_int; return mk(u, :slt_int, Bool, reverse(n[a].args)); end
        if n[a].op === :ult_int; return mk(u, :ule_int, Bool, reverse(n[a].args)); elseif n[a].op === :ule_int; return mk(u, :ult_int, Bool, reverse(n[a].args)); end
    elseif op === :and || op === :or
        a, b = args; isand = op === :and
        isconst(u, a) && return cval(u, a) === isand ? b : a
        isconst(u, b) && return cval(u, b) === isand ? a : b
        a == b && return a
        (n[a].op === :not && n[a].args[1] == b || n[b].op === :not && n[b].args[1] == a) && return konst(u, !isand)
        a > b && (args = [b, a])
    elseif op === :bitcast
        n[args[1]].ty === ty && return args[1]
        isconst(u, args[1]) && return konst(u, reinterpret(ty, cval(u, args[1])))
        n[args[1]].op === :bitcast && return mk(u, :bitcast, ty, [n[args[1]].args[1]])
    elseif haskey(INTR, op) && all(a -> isconst(u, a), args) && !(op in (:checked_sdiv_int, :checked_udiv_int, :checked_srem_int, :checked_urem_int, :sdiv_int, :udiv_int, :srem_int, :urem_int))
        x = op in (:sext_int, :zext_int, :trunc_int, :sitofp, :uitofp, :fptosi, :fptoui, :fpext, :fptrunc) ? INTR[op](ty, cval(u, args[1])) : INTR[op](map(a -> cval(u, a), args)...)
        x isa Num && return konst(u, x)
    elseif op === :sub_int && isconst(u, args[2]) && ty === Int64
        return mk(u, :add_int, ty, [args[1], konst(u, -cval(u, args[2]))])
    elseif op === :sub_int && args[1] == args[2]
        return konst(u, zero(ty))
    elseif op === :add_int && isconst(u, args[2])
        c = cval(u, args[2]); a = args[1]
        c === zero(ty) && return a
        n[a].op === :add_int && isconst(u, n[a].args[2]) && return mk(u, :add_int, ty, [n[a].args[1], konst(u, I.add_int(cval(u, n[a].args[2]), c))])
    elseif op === :mul_int && isconst(u, args[2])
        cval(u, args[2]) === one(ty) && return args[1]
        cval(u, args[2]) === zero(ty) && return args[2]
    elseif (op === :eq_int || op === :sle_int || op === :ule_int) && args[1] == args[2]
        return konst(u, true)
    elseif (op === :ne_int || op === :slt_int || op === :ult_int) && args[1] == args[2]
        return konst(u, false)
    elseif (op === :eq_int || op === :ne_int) && ty === Bool && n[args[1]].ty === Int64 && (d = apart(u, args[1], args[2])) !== nothing
        return konst(u, (d == 0) === (op === :eq_int))
    elseif (op === :eq_int || op === :ne_int) && isconst(u, args[2]) && n[args[1]].op === :add_int && isconst(u, n[args[1]].args[2]) && n[args[1]].ty === Int64
        # x + a == b  is  x == b - a, also when it wraps
        return mk(u, op, Bool, [n[args[1]].args[1], konst(u, I.sub_int(cval(u, args[2]), cval(u, n[args[1]].args[2])))])
    elseif op === :eq_int && n[args[1]].ty === Bool
        isconst(u, args[2]) && return cval(u, args[2]) ? args[1] : mk(u, :not, Bool, [args[1]])
        return mk(u, :not, Bool, [mk(u, :xor, Bool, args)])
    end
    push(u, Node(op, args, imm, ty, deepest(u, args)))
end

# ---------------------------------------------------------------- guards
cubenode(u, c::Cube) = foldl((a, l) -> mk(u, :and, Bool, [a, l[2] ? l[1] : mk(u, :not, Bool, [l[1]])]), c; init=konst(u, true))
function with(u, c::Cube, cond::Int, want::Bool)
    n = u.nodes[cond]
    n.op === :not && return with(u, c, n.args[1], !want)
    isconst(u, cond) && return cval(u, cond) === want ? c : nothing
    if want && n.op === :and || !want && n.op === :or
        d = with(u, c, n.args[1], want); d === nothing && return nothing
        return with(u, d, n.args[2], want)
    end
    any(==((cond, !want)), c) && return nothing
    any(==((cond, want)), c) && return c
    sort!(push!(copy(c), (cond, want)))
end
function join(u, cs::Vector{Cube})
    cs = unique(cs)
    again = true
    while again && length(cs) > 1
        again = false
        for i in 1:length(cs), j in 1:length(cs)
            i == j && continue
            if issubset(cs[i], cs[j]); deleteat!(cs, j); again = true; break; end
            length(cs[i]) == length(cs[j]) || continue
            d = setdiff(cs[i], cs[j])
            if length(d) == 1 && (d[1][1], !d[1][2]) in cs[j]
                m = filter(!=(d[1]), cs[i]); deleteat!(cs, sort([i, j])); push!(cs, m); again = true; break
            end
        end
    end
    length(cs) == 1 && return cs[1]
    common = reduce(intersect, cs)
    rest = [cubenode(u, setdiff(c, common)) for c in cs]
    r = with(u, sort(common), foldl((a, b) -> mk(u, :or, Bool, [a, b]), rest), true)
    r === nothing ? common : r
end

# ---------------------------------------------------------------- values
sc(u, x) = Sc(konst(u, x))
isbitsagg(T) = T isa DataType && isconcretetype(T) && isbitstype(T) && !isprimitivetype(T)

"A Julia value that is known now."
function lift(u, x)
    x isa Num && return sc(u, x)
    if x isa Tuple && length(x) > 8 && isbitstype(typeof(x)) && length(unique(typeof.(x))) == 1
        return table(u, x)
    end
    T = typeof(x)
    if isbitsagg(T) && fieldcount(T) > 0; return Agg(T, Val[lift(u, getfield(x, i)) for i in 1:fieldcount(T)]); end
    if x isa Union{Memory,Array}       # read when the loop starts, like an argument, since it may change or be one
        isbitstype(eltype(x)) || giveup("a global array of $(eltype(x))")
        return Arr(get!(u.arrof, (Same(x), ())) do; push!(u.arrs, ArrInfo(eltype(x), ndims(x), nothing, "global")); length(u.arrs); end)
    end
    Obj(x)
end
"A constant table by what it is: `(1, 2)` and `(1.0, 2.0)` are `isequal`, but not the same."
struct Same; x::Any; end
Base.:(==)(a::Same, b::Same) = a.x === b.x; Base.hash(a::Same, h::UInt) = hash(objectid(a.x), h)
function table(u, x)
    k = get!(u.arrof, Same(x)) do; push!(u.arrs, ArrInfo(typeof(x[1]), 1, x, "table")); length(u.arrs); end
    Arr(k)
end
known(v::Obj) = v.x
known(v::Poison) = giveup(v.why)
known(v) = giveup("a type or function found only while running")
tyof(u, v::Sc) = u.nodes[v.id].ty
tyof(u, v::Agg) = v.T
tyof(u, v::Obj) = typeof(v.x)
num(u, v::Sc) = v.id
num(u, v::Poison) = giveup(v.why)
num(u, v::Undef) = giveup("a value that isn't set")
num(u, v) = giveup("needs a number, got $(typeof(v)) $(v isa Obj ? typeof(v.x) : "")")
part(u, v::Poison, i) = v
part(u, v::Undef, i) = v
part(u, v::Agg, i) = v.parts[i]

"`c ? a : b` for values of any shape."
function choose(u, c::Int, a::Val, b::Val)
    a isa Undef && return b
    b isa Undef && return a
    a isa Poison && return a
    b isa Poison && return b
    isconst(u, c) && return cval(u, c) ? a : b
    if a isa Sc && b isa Sc
        ta, tb = tyof(u, a), tyof(u, b)
        ta === tb || return Poison("a value of two types, $ta and $tb")
        return Sc(mk(u, :select, ta, [c, a.id, b.id]))
    end
    if a isa Agg && b isa Agg
        a.T === b.T || return Poison("a value of two types, $(a.T) and $(b.T)")
        return Agg(a.T, Val[choose(u, c, x, y) for (x, y) in zip(a.parts, b.parts)])
    end
    a isa Arr && b isa Arr && a.id == b.id && return a
    a isa ARef && b isa ARef && a.arr == b.arr && return ARef(a.arr, mk(u, :select, Int64, [c, a.off, b.off]))
    a isa Obj && b isa Obj && a.x === b.x && return a
    (a isa Arr || a isa ARef) && return Poison("a choice between two arrays")
    Poison("a value of two types")
end

"The numbers in a value of type T, in order."
leaves(T) = isnum(T) ? Any[T] : isbitsagg(T) ? reduce(vcat, Any[leaves(fieldtype(T, i)) for i in 1:fieldcount(T)]; init=Any[]) : giveup("a value of type $T")
offsets(T, at=0) = isnum(T) ? Any[(at, T)] : isbitsagg(T) ? reduce(vcat, Any[offsets(fieldtype(T, i), at + Int(fieldoffset(T, i))) for i in 1:fieldcount(T)]; init=Any[]) : giveup("elements of type $T")
function build(T, xs::Vector{Int}, at=Ref(0))
    isnum(T) && (at[] += 1; return Sc(xs[at[]]))
    Agg(T, Val[build(fieldtype(T, i), xs, at) for i in 1:fieldcount(T)])
end
flat(u, v::Sc) = [v.id]
flat(u, v::Agg) = reduce(vcat, [flat(u, p) for p in v.parts]; init=Int[])
flat(u, v::Poison) = giveup(v.why)
flat(u, v::Undef) = giveup("a value that isn't set")
flat(u, v::Obj) = sizeof(typeof(v.x)) == 0 && isbitstype(typeof(v.x)) ? Int[] : giveup("a value of type $(typeof(v.x))")
flat(u, v) = giveup("an array where numbers are needed")

# ---------------------------------------------------------------- items
item!(u, kind, guard, what) = push!(u.items[end], Item(kind, guard, what, u.seq += 1))

function memversion(u, arr)
    # The innermost loop around here that writes this array, and how far its turn has come.
    for l in Iterators.reverse(u.cur)
        l == 0 && continue
        arr in u.loops[l].writes && return (l, get(u.memv, (l, arr), 0))
    end
    (0, get(u.memv, (0, arr), 0))
end

function load(u, arr, off, T)
    v = memversion(u, arr)
    esz = Base.aligned_sizeof(u.arrs[arr].T)
    ids = Int[]
    for (b, t) in offsets(T)
        s = deepest(u, [off]); loopdepth(u, v[1]) > loopdepth(u, s) && (s = v[1])
        x = push(u, Node(:load, [off], (arr, b, esz, v), t, s))
        # What this turn has stored already and not yet laid down
        for it in u.items[end]
            it.kind === :store && it.what[1] == arr && it.what[4] == v || continue
            k = findfirst(p -> p[1] == b, it.what[3]); k === nothing && continue
            same = mk(u, :eq_int, Bool, [off, it.what[2]])
            u.nodes[it.what[3][k][2]].ty === t || giveup("a store and a load of different types at one place")
            x = mk(u, :select, t, [mk(u, :and, Bool, [cubenode(u, it.guard), same]), it.what[3][k][2], x])
        end
        push!(ids, x)
    end
    build(T, ids)
end

function store!(u, arr, off, v::Val, guard)
    T = u.arrs[arr].T
    u.arrs[arr].val === nothing || giveup("a store into a constant table")
    xs = flat(u, v)
    for l in u.cur; l != 0 && push!(u.loops[l].writes, arr); end
    item!(u, :store, guard, (arr, off, [(b, x) for ((b, _), x) in zip(offsets(T), xs)], memversion(u, arr)))
end

# ---------------------------------------------------------------- reading code
struct Code
    ci::Any
    blocks::Any                     # CFG
    dead::Vector{Bool}              # blocks that can only end in an error
    rpo::Vector{Int}
    idom::Vector{Int}
    loopof::Vector{Int}             # innermost loop header of a block, or 0
    heads::Dict{Int,Vector{Int}}    # header => blocks of its loop
    up::Dict{Int,Int}               # header => header around it
end

const CODES = Dict{Any,Any}()
function analyze(ci)
    cfg = CC.compute_basic_blocks(ci.code)
    B = cfg.blocks; n = length(B)
    seen = falses(n); post = Int[]
    function dfs(b); seen[b] = true; for s in B[b].succs; s > 0 && !seen[s] && dfs(s); end; push!(post, b); end
    dfs(1); rpo = reverse(post); num = zeros(Int, n); for (i, b) in enumerate(rpo); num[b] = i; end
    idom = zeros(Int, n); idom[1] = 1
    meet(a, b) = (while a != b; while num[a] > num[b]; a = idom[a]; end; while num[b] > num[a]; b = idom[b]; end; end; a)
    changed = true
    while changed
        changed = false
        for b in rpo[2:end]
            d = 0
            for p in B[b].preds; p > 0 && num[p] > 0 && idom[p] != 0 && (d = d == 0 ? p : meet(d, p)); end
            if d != idom[b]; idom[b] = d; changed = true; end
        end
    end
    dom(a, b) = (while num[b] > num[a]; b = idom[b]; end; a == b)
    heads = Dict{Int,Vector{Int}}()
    for b in rpo, s in B[b].succs
        if num[s] <= num[b]
            dom(s, b) || giveup("a jump into the middle of a loop")
            body = get!(heads, s, [s]); work = [b]
            while !isempty(work); x = pop!(work); x in body && continue; push!(body, x); append!(work, filter(p -> p > 0 && num[p] > 0, B[x].preds)); end
        end
    end
    loopof = zeros(Int, n)
    for (h, body) in sort(collect(heads); by=x -> -length(x[2])), b in body; loopof[b] = h; end
    up = Dict{Int,Int}()
    for h in keys(heads)
        best = 0
        for (g, body) in heads; g != h && h in body && (best == 0 || length(body) < length(heads[best])) && (best = g); end
        up[h] = best
    end
    dead = falses(n)
    for b in reverse(rpo)
        t = ci.code[last(B[b].stmts)]
        dead[b] = t isa Core.ReturnNode ? !isdefined(t, :val) : !isempty(B[b].succs) && all(s -> num[s] > num[b] && dead[s], B[b].succs)
    end
    Code(ci, B, dead, rpo, idom, loopof, heads, up)
end

struct Frame
    code::Code
    args::Vector{Val}
    env::Vector{Any}
    sp::Any                         # static parameters
    loopid::Dict{Int,Int}           # header => loop in the unit, while it is being read or after
    outs::Dict{Tuple{Int,Int},Any}
    live::Any                       # for the top function: gives values from before the loop
end

function mitype(ex)
    x = ex.args[1]
    x isa Core.CodeInstance && (x = x.def)
    x isa Core.MethodInstance ? x : x.def
end
function codeof(mi)
    get!(CODES, mi) do
        r = Base.code_typed_by_type(mi.specTypes; optimize=true)
        length(r) == 1 || giveup("no single code for $(mi.def.name)")
        r[1][1] isa Core.CodeInfo || giveup("no code for $(mi.def.name)")
        (analyze(tailcalls(r[1][1], mi)), r[1][2])
    end
end

"A function that calls itself only as its last act is a loop: each such call sets the arguments anew and starts over."
function tailcalls(ci, mi)
    code = ci.code; sites = [i for (i, st) in enumerate(code) if st isa Expr && st.head === :invoke && mitype(st) == mi && ci.ssavaluetypes[i] !== Union{}]
    isempty(sites) && return ci
    function last_(i)
        v = Core.SSAValue(i); j = i + 1; from = i
        for _ in 1:20
            st = code[j]
            if st isa Core.ReturnNode; return isdefined(st, :val) && st.val === v
            elseif st isa Core.GotoNode; from = j; j = st.label
            elseif st isa Core.PhiNode
                k = findfirst(==(from), st.edges)
                k !== nothing && isassigned(st.values, k) && st.values[k] === v && (v = Core.SSAValue(j)); j += 1
            elseif st === nothing; from = j; j += 1
            else return false; end
        end
        false
    end
    all(last_, sites) || return ci
    na = Int(mi.def.nargs) - 1; mi.def.isva && return ci; up = na + 1
    fix(x) = x isa Core.SSAValue ? Core.SSAValue(x.id + up) : x isa Core.Argument && x.n >= 2 ? Core.SSAValue(x.n) : x isa Core.SlotNumber && x.id >= 2 ? Core.SSAValue(x.id) : x
    function redo(i, st)
        i in sites && return Core.GotoNode(2)
        if st isa Core.PhiNode
            vs = Vector{Any}(undef, length(st.values)); for k in eachindex(vs); isassigned(st.values, k) && (vs[k] = fix(st.values[k])); end
            return Core.PhiNode(Int32[e + up for e in st.edges], vs)
        end
        st isa Core.GotoNode ? Core.GotoNode(st.label + up) : st isa Core.GotoIfNot ? Core.GotoIfNot(fix(st.cond), st.dest + up) : st isa Core.ReturnNode ? (isdefined(st, :val) ? Core.ReturnNode(fix(st.val)) : st) :
            st isa Core.PiNode ? Core.PiNode(fix(st.val), st.typ) : st isa Expr ? Expr(st.head, Any[fix(x) for x in st.args]...) : fix(st)
    end
    new = Any[Core.GotoNode(2)]
    for n in 2:na+1; push!(new, Core.PhiNode(Int32[1; [i + up for i in sites]], Any[Core.Argument(n); [fix(code[i].args[n+1]) for i in sites]])); end
    append!(new, Any[redo(i, st) for (i, st) in enumerate(code)])
    c = copy(ci); c.code = new; c.ssavaluetypes = Any[Any; [CC.widenconst(ci.slottypes[n]) for n in 2:na+1]; ci.ssavaluetypes]; c.ssaflags = zeros(UInt32, length(new)); c
end

"The type of error that a function which only fails throws, or `nothing` if that isn't certain."
function throws(mi, seen=Set{Any}())
    if base(mi.def)
        n = mi.def.name; s = string(n)
        n in (:throw_boundserror, :_throw_boundserror_indices, :throw_checksize_error) && return "BoundsError"
        n === :error && mi.specTypes === Tuple{typeof(error), String} && return "ErrorException"
        for (part, kind) in ("domain" => "DomainError", "inexact" => "InexactError", "overflow" => "OverflowError"); occursin(part, s) && return kind; end
    end
    T = thrown(mi); T isa DataType && isconcretetype(T) && return string(nameof(T))
    mi in seen && return nothing; push!(seen, mi)
    c = try codeof(mi)[1] catch; return nothing; end
    isempty(c.heads) ? dying(c, 1, seen)[1] : nothing
end
# rc1 names a global by the record of what it was bound to in this world.
bound(x::Core.BindingPartition) = isdefined(x, :restriction) ? x.restriction : nothing
resolve(x) = x isa Core.BindingPartition ? bound(x) : x isa GlobalRef ? (isdefined(x.mod, x.name) ? getglobal(x.mod, x.name) : nothing) : x isa QuoteNode ? x.value : x
function argty(ci, a)
    a isa Core.SSAValue && return CC.widenconst(ci.ssavaluetypes[a.id])
    a isa Core.Argument && return CC.widenconst(ci.slottypes[a.n])
    a isa Core.SlotNumber && return CC.widenconst(ci.slottypes[a.id])
    typeof(resolve(a))
end

function arg(u, fr::Frame, a)
    if a isa Core.SSAValue
        v = fr.env[a.id]
        if v === nothing
            fr.live === nothing && return Undef()
            return fr.env[a.id] = fr.live(a)
        end
        b = blockof(fr.code, a.id); h = fr.code.loopof[b]
        # A value from inside a loop that has ended: what it was in the last turn.
        while h != 0
            l = get(fr.loopid, h, 0)
            if l != 0 && !(l in u.cur); v = outof(u, l, v); end
            h = fr.code.up[h]
        end
        return v
    end
    if a isa Core.Argument || a isa Core.SlotNumber
        n = a isa Core.Argument ? a.n : a.id
        return isassigned(fr.args, n) ? fr.args[n] : (fr.args[n] = fr.live(a))
    end
    a isa Expr && a.head === :static_parameter && return lift(u, fr.sp[a.args[1]])
    lift(u, resolve(a))
end
blockof(c::Code, i) = searchsortedlast([first(b.stmts) for b in c.blocks], i)

function outof(u, l, v::Sc)
    n = u.nodes[v.id]
    # Does it depend on a turn of `l`, or of a loop inside `l`?
    s = n.scope
    while s != 0 && s != l; s = u.loops[s].parent; end
    s == l || return v
    n.op === :out && n.imm == l && return v
    Sc(push(u, Node(:out, [v.id], l, n.ty, u.loops[l].parent)))
end
outof(u, l, v::Agg) = Agg(v.T, Val[outof(u, l, p) for p in v.parts])
outof(u, l, v::ARef) = ARef(v.arr, outof(u, l, Sc(v.off)).id)
outof(u, l, v::Val) = v

# `flat`: a loop written out turn by turn. Who leaves it goes on with the turn around it, so the others have to say that they stayed.
"""
Reads the blocks in `blocks` (a loop's body or a whole function), in order, from the block `start` with `guard`.
Gives the edges that leave, as (from, to, guard), and those back to `start`.
"""
function region!(u, fr::Frame, blocks, start, guard::Cube, inner; flat=false)
    c = fr.code; inside = Set(blocks)
    ein = Dict{Int,Vector{Tuple{Int,Cube}}}(start => [(0, guard)])
    out = Tuple{Int,Int,Cube,Int}[]; back = Tuple{Int,Cube}[]
    skip = Set{Int}()
    edge!(a, b, g) = b == start && inner ? push!(back, (a, g)) : b in inside ? push!(get!(ein, b, Tuple{Int,Cube}[]), (a, g)) : push!(out, (a, b, g, u.seq += 1))
    gone(b) = c.dead[b] || inner && !flat && !(b in inside)
    for b in c.rpo
        b in inside && !(b in skip) || continue
        es = get(ein, b, nothing); es === nothing && continue
        g = join(u, Cube[e[2] for e in es])
        if b != start || !inner
            h = haskey(c.heads, b) ? b : 0
            if h != 0
                exits = loop!(u, fr, h, es, g)
                union!(skip, c.heads[h])
                # Who left this loop too, or failed, is no longer here; the others needn't say that they didn't.
                left = Lit[]
                for (a, t, eg, w) in exits
                    c.dead[t] ? deadend!(u, fr, t, eg) : edge!(a, t, Cube(setdiff(eg, left)))
                    w != 0 && gone(t) && push!(left, (w, false))
                end
                continue
            end
            # Merge what comes in.
            for i in c.blocks[b].stmts
                p = c.ci.code[i]
                p === nothing && continue
                p isa Core.PhiNode || break
                fr.env[i] = merge(u, fr, p, es, g)
            end
        end
        block!(u, fr, b, g, edge!, gone)
    end
    out, back
end

function merge(u, fr, p, es, g)
    v = Undef()
    for (a, eg) in Iterators.reverse(es)
        k = findfirst(e -> blockof(fr.code, Int(e)) == a, p.edges); k === nothing && continue
        isassigned(p.values, k) || continue
        w = arg(u, fr, p.values[k])
        v = v isa Undef ? w : choose(u, cubenode(u, Cube(setdiff(eg, g))), w, v)
    end
    v
end

"A block that can only end in an error."
function deadend!(u, fr, b, g)
    kind, why = dying(fr.code, b)
    kind === nothing ? item!(u, :giveup, g, why) : item!(u, :fail, g, kind)
end
"What code that can only end in an error throws, from block `b` on: the name of the type, or `nothing` and why it isn't certain."
function dying(c, b, seen=Set{Any}())
    for _ in 1:20
        for i in c.blocks[b].stmts
            st = c.ci.code[i]
            st isa Expr || continue
            w = writes(c.ci, i, "the code before an error", Set{Any}()); w === nothing || return nothing, "an error after something is written: $w"
            last_ = st.head === :invoke && c.ci.ssavaluetypes[i] === Union{} || st.head === :call && resolve(st.args[1]) === Core.throw
            # What comes before the error may fail in another way.
            last_ || surely(c.ci, i) || return nothing, "several ways to an error"
            last_ && st.head === :invoke && return throws(mitype(st), seen), "an error whose type isn't certain"
            last_ && (T = argty(c.ci, st.args[2]); return (T isa DataType && T <: Exception ? string(nameof(T)) : nothing), "an error whose type isn't certain")
        end
        s = unique(filter(x -> x > 0, c.blocks[b].succs)); isempty(s) && break
        length(s) == 1 || return nothing, "several ways to an error"
        b = first(s)
    end
    nothing, "an error whose type isn't certain"
end
"Does this statement surely not fail?"
function surely(ci, i)
    st = ci.code[i]
    st.head === :throw_undef_if_not && return false
    if st.head === :call && resolve(st.args[1]) === Core.memoryrefnew; return !(length(st.args) >= 4 && st.args[4] === true); end
    st.head === :invoke || return true
    mi = mitype(st); base(mi.def) && texts(mi.def) && return true
    thrown(mi) === Union{} && return true
    f = resolve(st.args[2]); f isa Union{Type,Function} && sizeof(typeof(f)) in (0, sizeof(DataType)) || return false
    (try Base.infer_exception_type(f, Tuple{Any[argty(ci, x) for x in st.args[3:end]]...}) catch; Any end) === Union{}      # for the types at this call
end
"The types that Julia knows a function's errors to have."
thrown(mi) = isdefined(mi, :cache) ? CC.widenconst(mi.cache.exctype) : Any

function block!(u, fr, b, g, edge!, gone)
    c = fr.code; stmts = c.blocks[b].stmts
    if c.dead[b]; deadend!(u, fr, b, g); return; end
    for i in stmts
        st = c.ci.code[i]
        if st isa Core.PhiNode || st === nothing; continue
        elseif st isa Core.GotoNode
            to = blockof(c, st.label); edge!(b, to, g); return
        elseif st isa Core.GotoIfNot
            cv = arg(u, fr, st.cond)
            if !(cv isa Sc); item!(u, :giveup, g, cv isa Poison ? cv.why : "a condition that isn't known"); return; end
            cond = cv.id; no = blockof(c, st.dest); yes = b + 1
            for (to, want) in ((no, false), (yes, true))
                eg = with(u, g, cond, want); eg === nothing && continue
                if c.dead[to]; deadend!(u, fr, to, eg)
                else
                    # When the other way ends in an error or leaves the loop, whoever is still here took this one.
                    other = want ? no : yes
                    edge!(b, to, gone(other) && !gone(to) ? g : eg)
                end
            end
            return
        elseif st isa Core.ReturnNode
            edge!(b, -1, g); fr.outs[(b, 0)] = arg(u, fr, st.val); return
        else
            ty = CC.widenconst(c.ci.ssavaluetypes[i])
            fr.env[i] = try
                statement(u, fr, st, ty, g)
            catch e
                e isa GiveUp || rethrow()
                # Only a lane that gets here gives up. `surely` looks later whether all do.
                item!(u, :giveup, g, e.why); Undef()
            end
            # A call that never comes back
            if ty === Union{}; return; end
        end
    end
    edge!(b, b + 1, g)
end

function statement(u, fr, st, ty, g)
    st isa Core.PiNode && return arg(u, fr, st.val)
    st isa Expr || return arg(u, fr, st)
    h = st.head
    if h === :call
        f = resolve(st.args[1]); f isa Core.SSAValue && giveup("calls a value")
        return builtin(u, f, Val[arg(u, fr, a) for a in st.args[2:end]], ty, g)
    elseif h === :invoke
        mi = mitype(st)
        return call(u, mi, Val[arg(u, fr, a) for a in st.args[2:end]], ty, g)
    elseif h === :new
        T = st.args[1]; T = T isa Type ? T : (v = arg(u, fr, T); v isa Obj ? v.x : giveup("makes an object of unknown type"))
        T isa DataType && isconcretetype(T) && !ismutabletype(T) || giveup("allocates in the loop: $(T)")
        fieldcount(T) == 0 && return Obj(T.instance)
        return Agg(T, Val[arg(u, fr, a) for a in st.args[2:end]])
    elseif h === :boundscheck
        return sc(u, st.args[1] === true)
    elseif h === :loopinfo
        for a in st.args; a === Symbol("julia.simdloop") && curloop(u) != 0 && (u.loops[curloop(u)].simd = true); end
        return Obj(nothing)
    elseif h in (:meta, :inbounds, :gc_preserve_begin, :gc_preserve_end, :aliasscope, :popaliasscope, :code_coverage_effect)
        return Obj(nothing)
    elseif h === :throw_undef_if_not
        n = st.args[1]; c = arg(u, fr, st.args[2]); c isa Obj && c.x === true && return Obj(nothing)
        gb = c isa Obj ? g : with(u, g, c.id, false); gb === nothing || item!(u, n isa Symbol && n !== Symbol("##getfield##") && n !== :getfield ? :fail : :giveup, gb, "UndefVarError"); return Obj(nothing)
    elseif h === :static_parameter
        return lift(u, fr.sp[st.args[1]])
    elseif h === :foreigncall
        n = st.args[1]; giveup("calls C: $(n isa Expr ? n.args[1] : n)")
    end
    giveup("a statement of kind $h")
end

const FAST = Dict(:add_float_fast => 1, :sub_float_fast => 1, :mul_float_fast => 1, :div_float_fast => 1, :neg_float_fast => 1, :lt_float_fast => 1, :le_float_fast => 1, :eq_float_fast => 1, :ne_float_fast => 1, :sqrt_llvm_fast => 1, :min_float_fast => 1, :max_float_fast => 1)
const PLAIN = Set([:add_int, :sub_int, :mul_int, :neg_int, :and_int, :or_int, :xor_int, :shl_int, :lshr_int, :ashr_int, :ctpop_int, :ctlz_int, :cttz_int, :bswap_int, :bitreverse_int, :flipsign_int,
    :add_float, :sub_float, :mul_float, :div_float, :neg_float, :abs_float, :copysign_float, :sqrt_llvm, :fma_float, :muladd_float, :floor_llvm, :ceil_llvm, :trunc_llvm, :rint_llvm, :min_float, :max_float])
const COMPARE = Set([:eq_int, :ne_int, :slt_int, :sle_int, :ult_int, :ule_int, :eq_float, :ne_float, :lt_float, :le_float, :fpiseq])
const CONVERT = Set([:sext_int, :zext_int, :trunc_int, :sitofp, :uitofp, :fptosi, :fptoui, :fpext, :fptrunc])
const DIVS = Dict(:checked_sdiv_int => :sdiv_int, :checked_udiv_int => :udiv_int, :checked_srem_int => :srem_int, :checked_urem_int => :urem_int, :sdiv_int => :sdiv_int, :udiv_int => :udiv_int, :srem_int => :srem_int, :urem_int => :urem_int)

function same(u, a::Val, b::Val)
    if a isa Sc && b isa Sc
        ta, tb = tyof(u, a), tyof(u, b); ta === tb || return konst(u, false)
        ta <: AbstractFloat && return mk(u, :fpiseq, Bool, [a.id, b.id])
        return mk(u, :eq_int, Bool, [a.id, b.id])
    elseif a isa Agg && b isa Agg
        a.T === b.T || return konst(u, false)
        return foldl((x, y) -> mk(u, :and, Bool, [x, y]), [same(u, x, y) for (x, y) in zip(a.parts, b.parts)]; init=konst(u, true))
    elseif a isa Obj && b isa Obj; return konst(u, a.x === b.x)
    elseif a isa Arr && b isa Arr && a.id == b.id; return konst(u, true)
    elseif (a isa Obj) != (b isa Obj) && !(a isa Poison) && !(b isa Poison) && !(a isa Undef) && !(b isa Undef); return konst(u, false)
    end
    a isa Poison && giveup(a.why); b isa Poison && giveup(b.why)
    giveup("compares objects")
end

function builtin(u, f, a::Vector{Val}, ty, g)
    if f isa Core.IntrinsicFunction
        name = Symbol(Base.nameof(f))
        for v in a; v isa Poison && giveup(v.why); end
        haskey(FAST, name) && giveup("fast-math: the bits aren't fixed")
        if name === :bitcast
            T = known(a[1]); T <: Ptr && giveup("a pointer"); return Sc(mk(u, :bitcast, T, [num(u, a[2])]))
        elseif name === :not_int
            x = num(u, a[1]); T = u.nodes[x].ty
            return T === Bool ? Sc(mk(u, :not, Bool, [x])) : Sc(mk(u, :xor_int, T, [x, konst(u, reinterpret(T, ~zero(uty(T))))]))
        elseif name in (:and_int, :or_int, :xor_int) && ty === Bool
            return Sc(mk(u, name === :and_int ? :and : name === :or_int ? :or : :xor, Bool, [num(u, a[1]), num(u, a[2])]))
        elseif name === :muladd_float
            return Sc(mk(u, :muladd_float, ty, Int[num(u, x) for x in a]))
        elseif name === :have_fma; return sc(u, true)
        elseif name in PLAIN
            ids = Int[num(u, x) for x in a]
            T = u.nodes[ids[1]].ty; isnum(T) || giveup("$name on $T")
            return Sc(mk(u, name, T, ids))
        elseif name in COMPARE
            ids = Int[num(u, x) for x in a]; isnum(u.nodes[ids[1]].ty) || giveup("$name on $(u.nodes[ids[1]].ty)")
            return Sc(mk(u, name, Bool, ids))
        elseif name in CONVERT
            T = known(a[1]); x = num(u, a[2]); (isnum(T) && isnum(u.nodes[x].ty)) || giveup("$name to $T")
            return Sc(mk(u, name, T, [x]))
        elseif haskey(DIVS, name)
            x, y = num(u, a[1]), num(u, a[2]); T = u.nodes[x].ty
            isnum(T) || giveup("$name on $T")
            if !(isconst(u, y) && cval(u, y) !== zero(T) && (T <: Unsigned || cval(u, y) !== -one(T)))
                bad = mk(u, :eq_int, Bool, [y, konst(u, zero(T))])
                if T <: Signed && name in (:checked_sdiv_int, :sdiv_int)
                    bad = mk(u, :or, Bool, [bad, mk(u, :and, Bool, [mk(u, :eq_int, Bool, [y, konst(u, -one(T))]), mk(u, :eq_int, Bool, [x, konst(u, typemin(T))])])])
                end
                gb = with(u, g, bad, true); gb === nothing || item!(u, :fail, gb, "DivideError")
            end
            return Sc(mk(u, DIVS[name], T, [x, y]))
        elseif name in (:checked_sadd_int, :checked_ssub_int, :checked_uadd_int, :checked_usub_int, :checked_smul_int, :checked_umul_int)
            x, y = num(u, a[1]), num(u, a[2]); T = u.nodes[x].ty
            isnum(T) || giveup("$name on $T")
            op = occursin("add", string(name)) ? :add_int : occursin("sub", string(name)) ? :sub_int : :mul_int
            r = mk(u, op, T, [x, y])
            return Agg(Tuple{T,Bool}, Val[Sc(r), Sc(mk(u, Symbol("over_", string(name)[9:end]), Bool, [x, y]))])
        end
        giveup("the operation $name")
    elseif f === Core.ifelse
        return choose(u, num(u, a[1]), a[2], a[3])
    elseif f === Core.:(===)
        return Sc(same(u, a[1], a[2]))
    elseif f === Core.tuple
        return Agg(ty isa DataType && isconcretetype(ty) ? ty : Tuple{(tyofval(u, x) for x in a)...}, a)
    elseif f === Core.getfield
        return field(u, a[1], a[2], ty, g, length(a) >= 3 ? a[3] : nothing)
    elseif f === Core.memoryrefnew
        r = a[1]
        if length(a) == 1
            r isa Arr && return ARef(r.id, konst(u, 0))
            giveup("a reference into an object")
        end
        r isa ARef || (r isa Arr ? (r = ARef(r.id, konst(u, 0))) : num(u, r))
        off = mk(u, :add_int, Int64, [r.off, mk(u, :add_int, Int64, [num(u, a[2]), konst(u, -1)])])
        if length(a) == 3 && !(a[3] isa Sc && isval(u, a[3].id, false))
            ok = mk(u, :ult_int, Bool, [mk(u, :bitcast, UInt64, [off]), mk(u, :bitcast, UInt64, [len(u, r.arr)])])
            gb = with(u, g, ok, false); gb === nothing || item!(u, :fail, gb, "BoundsError")
        end
        return ARef(r.arr, off)
    elseif f === Core.memoryrefoffset
        return Sc(mk(u, :add_int, Int64, [a[1].off, konst(u, 1)]))
    elseif f === Core.memoryrefget
        r = a[1]; r isa ARef || giveup("a load that isn't from an array"); return load(u, r.arr, r.off, u.arrs[r.arr].T)
    elseif f === Core.memoryrefset!
        r = a[1]; r isa ARef || giveup("a store that isn't into an array"); store!(u, r.arr, r.off, a[2], g); return a[2]
    elseif f === Core.sizeof; return sc(u, sizeof(known(a[1])))
    elseif f === Core.typeassert || f === Core.isa || f === Core.typeof || f === Core.isdefined || f === Core.apply_type
        f === Core.typeassert && return a[1]
        giveup("asks for a type while running")
    elseif f === Core.setfield!; giveup("changes an object, or grows an array")
    elseif f === Core.throw; return Undef()
    end
    giveup("calls $(f isa Function ? nameof(f) : typeof(f)), found only while running")
end
tyofval(u, v::Sc) = tyof(u, v); tyofval(u, v::Agg) = v.T; tyofval(u, v::Obj) = v.x isa Type ? Type{v.x} : typeof(v.x)
tyofval(u, v::Arr) = (x = u.arrs[v.id]; Array{x.T,x.nd}); tyofval(u, v::Poison) = giveup(v.why); tyofval(u, v) = giveup("a tuple of references")

dim(u, arr, d) = (x = u.arrs[arr]; x.val !== nothing ? konst(u, length(x.val)) : push(u, Node(:dim, Int[], (arr, d), Int64, 0)))
len(u, arr) = (x = u.arrs[arr]; foldl((p, d) -> mk(u, :mul_int, Int64, [p, dim(u, arr, d)]), 2:x.nd; init=dim(u, arr, 1)))

function field(u, v, name, ty, g, bc)
    v isa Poison && giveup(v.why); v isa Undef && giveup("a value that isn't set")
    if v isa Arr
        x = u.arrs[v.id]
        k = name isa Obj ? name.x : isconst(u, name.id) ? cval(u, name.id) : nothing
        if x.val isa Tuple      # a constant table, read at an index
            i = num(u, name); off = mk(u, :add_int, Int64, [i, konst(u, -1)])
            if !(bc isa Sc && isval(u, bc.id, false))
                ok = mk(u, :ult_int, Bool, [mk(u, :bitcast, UInt64, [off]), konst(u, UInt64(length(x.val)))])
                gb = with(u, g, ok, false); gb === nothing || item!(u, :fail, gb, "BoundsError")
            end
            return load(u, v.id, off, x.T)
        end
        k === :size && return Agg(NTuple{x.nd,Int}, Val[Sc(dim(u, v.id, d)) for d in 1:x.nd])
        k === :ref && return ARef(v.id, konst(u, 0))
        k === :length && return Sc(len(u, v.id))
        giveup("the field $k of an array")
    elseif v isa ARef
        k = name isa Obj ? name.x : nothing
        k === :mem && return Arr(v.arr)
        giveup("a pointer into an array")
    elseif v isa Agg
        if name isa Obj; return v.parts[Base.fieldindex(v.T, name.x)]; end
        if isconst(u, name.id); return v.parts[Int(cval(u, name.id))]; end
        n = length(v.parts); n <= 8 || giveup("picks one of $n fields while running")
        ok = mk(u, :ult_int, Bool, [mk(u, :bitcast, UInt64, [mk(u, :add_int, Int64, [name.id, konst(u, -1)])]), konst(u, UInt64(n))])
        gb = with(u, g, ok, false); gb === nothing || item!(u, :fail, gb, "BoundsError")
        r = v.parts[n]
        for k in n-1:-1:1; r = choose(u, mk(u, :eq_int, Bool, [name.id, konst(u, k)]), v.parts[k], r); end
        return r
    elseif v isa Obj
        name isa Obj && return lift(u, getfield(v.x, name.x))
        isconst(u, name.id) && return lift(u, getfield(v.x, cval(u, name.id)))
    end
    giveup("the field of a $(v isa Obj ? typeof(v.x) : typeof(v))")
end

function call(u, mi, a::Vector{Val}, ty, g)
    if ty === Union{}
        w = base(mi.def) ? nothing : writer(mi); w === nothing ? failure!(u, g, throws(mi)) : item!(u, :giveup, g, "an error after something is written: $w"); return Undef()
    end
    haskey(u.recof, mi) && return reccall(u, u.recof[mi], a, g)
    if any(==(mi), u.stack); throw(Recursive(mi)); end
    length(u.stack) > 40 && giveup("calls too deep")
    if isrecursive(mi)
        return newrec!(u, mi, a, g)
    end
    code, rt = codeof(mi)
    push!(u.stack, mi); u.depth += 1
    try
        return inline(u, mi, code, a, g)
    finally
        pop!(u.stack); u.depth -= 1
    end
end

function inline(u, mi, code, a, g)
    n = length(code.ci.slottypes)
    # A last argument that takes the rest
    if mi.def.isva && length(a) >= mi.def.nargs
        k = Int(mi.def.nargs); rest = a[k:end]
        a = Val[a[1:k-1]; isempty(rest) ? Obj(()) : Agg(Tuple{(tyofval(u, x) for x in rest)...}, rest)]
    end
    fr = Frame(code, a, Any[nothing for _ in code.ci.code], mi.sparam_vals, Dict(), Dict(), nothing)
    out, _ = region!(u, fr, code.rpo, 1, g, false)
    v = Undef()
    for (b, _, eg, _) in Iterators.reverse(out)
        w = fr.outs[(b, 0)]
        v = v isa Undef ? w : choose(u, cubenode(u, Cube(setdiff(eg, g))), w, v)
    end
    v
end

# ---------------------------------------------------------------- loops
"""
An inner loop whose turns are all known now (`for dj in -1:1`, or a power with a constant exponent) is written out, turn by turn.
Gives `nothing` if a turn's end depends on data, or after 16 turns.
"""
function unroll!(u, fr, h, phis, inits, g)
    c = fr.code; body = c.heads[h]; vals = copy(inits); saved = (length(u.items[end]), u.seq, copy(u.memv), length(u.nodes))
    undo() = (resize!(u.items[end], saved[1]); u.seq = saved[2]; u.memv = copy(saved[3]); nothing)
    all(v -> !(v isa Poison), vals) || return nothing
    for turn in 1:16
        for (k, i) in enumerate(phis); fr.env[i] = vals[k]; end
        out, back = region!(u, fr, body, h, g, true; flat=true)
        isempty(back) && return Tuple{Int,Int,Cube,Int}[(a, t, eg, 0) for (a, t, eg, _) in out]
        isempty(out) || return undo()
        length(u.nodes) - saved[4] > 4000 && return undo()
        gb = join(u, Cube[b[2] for b in back]); new = Val[]
        for (k, i) in enumerate(phis)
            v = Undef()
            for (a, eg) in Iterators.reverse(back)
                p = c.ci.code[i]; e = findfirst(x -> blockof(c, Int(x)) == a, p.edges); (e === nothing || !isassigned(p.values, e)) && continue
                w = arg(u, fr, p.values[e]); v = v isa Undef ? w : choose(u, cubenode(u, Cube(setdiff(eg, gb))), w, v)
            end
            push!(new, v)
        end
        vals = new; g = gb
    end
    undo()
end

"Reads the loop with header `h`. Gives its ways out: from, to, guard, and the condition that tells which."
function loop!(u, fr, h, es, g; inits=nothing)
    c = fr.code; body = c.heads[h]
    phis = Int[]
    for i in c.blocks[h].stmts; p = c.ci.code[i]; p === nothing && continue; p isa Core.PhiNode || break; push!(phis, i); end
    inits === nothing && (inits = Val[merge(u, fr, c.ci.code[i], es, g) for i in phis])
    if curloop(u) != 0; r = unroll!(u, fr, h, phis, inits, g); r === nothing || return r; end
    # What this turn has stored so far is laid down before an inner loop starts.
    for a in unique([it.what[1] for it in u.items[end] if it.kind === :store]); u.memv[(curloop(u), a)] = get(u.memv, (curloop(u), a), 0) + 1; end
    # Read the body until nothing more is learned: which values never change, which are the same, what is written.
    known = Dict{Int,Any}()          # phi => value outside the loop
    same_ = [something(findfirst(j -> eqval(inits[j], inits[k]), 1:k-1), k) for k in eachindex(inits)]    # first taken to be equal, until a pass shows otherwise
    writes = Set{Int}()
    saved = (length(u.items[end]), u.seq, copy(u.memv))
    for pass in 1:40
        id = length(u.loops) + 1
        L = Loop(id, curloop(u), g, DataType[], Int[], Int[], Int[], Item[], 0, copy(writes), false, Dict())
        push!(u.loops, L); push!(u.cur, id); push!(u.items, Item[]); fr.loopid[h] = id
        slots = Any[]
        for (k, i) in enumerate(phis)
            if haskey(known, k); fr.env[i] = known[k]; push!(slots, nothing); continue; end
            if same_[k] != k; fr.env[i] = fr.env[phis[same_[k]]]; push!(slots, nothing); continue; end
            v = inits[k]
            T = v isa Sc || v isa Agg ? tyofval(u, v) : v isa Undef ? CC.widenconst(c.ci.ssavaluetypes[i]) : nothing
            if v isa Obj && sizeof(typeof(v.x)) == 0; fr.env[i] = v; push!(slots, nothing); continue; end
            if v isa Arr; fr.env[i] = v; push!(slots, (:same,)); continue; end        # an array that stays the same one
            if v isa ARef                    # a place that moves along an array
                n = newphi!(u, L, Int64, v.off); fr.env[i] = ARef(v.arr, n); push!(slots, (:ref, v.arr, length(L.phi))); continue
            end
            if T === nothing || !(isnum(T) || isbitsagg(T));
                pop!(u.cur); pop!(u.items); giveup(v isa Poison ? v.why : v isa Arr ? "exchanges arrays between turns" : "a loop value of type $(T === nothing ? typeof(v) : T)")
            end
            xs = v isa Undef ? Int[konst(u, zeroof(t)) for t in leaves(T)] : flat(u, v)
            at = length(L.phi) + 1
            ids = Int[newphi!(u, L, u.nodes[x].ty, x) for x in xs]
            fr.env[i] = build(T, ids); push!(slots, (:num, T, at:at+length(xs)-1))
        end
        local out, back
        try
            out, back = region!(u, fr, body, h, Cube(), true)
        catch
            pop!(u.cur); pop!(u.items); rethrow()
        end
        learned = false; still = Int[]          # variables that didn't change in this pass
        gb = isempty(back) ? Cube() : join(u, Cube[b[2] for b in back])
        nexts = Any[]
        for (k, i) in enumerate(phis)
            slots[k] === nothing && same_[k] == k && (push!(nexts, nothing); continue)
            v = Undef()
            for (a, eg) in Iterators.reverse(back)
                p = c.ci.code[i]; e = findfirst(x -> blockof(c, Int(x)) == a, p.edges)
                (e === nothing || !isassigned(p.values, e)) && continue
                w = arg(u, fr, p.values[e]); v = v isa Undef ? w : choose(u, cubenode(u, Cube(setdiff(eg, gb))), w, v)
            end
            push!(nexts, v)
            if same_[k] == k && slots[k] != (:same,) && (v isa Undef || eqval(v, fr.env[i])); push!(still, k); end
        end
        old = copy(same_)
        for k in eachindex(phis)
            j = old[k]; j == k && continue
            haskey(known, k) && continue
            eqval(nexts[k], haskey(known, j) ? known[j] : nexts[j]) && continue
            m = findfirst(m -> old[m] == j && same_[m] == m && m != j && eqval(nexts[m], nexts[k]), 1:k-1)
            same_[k] = something(m, k); learned = true
        end
        if L.writes != writes; union!(writes, L.writes); learned = true; end
        # What a pass shows holds only if all that it took for granted does: which variables are equal, and what isn't written.
        if !learned && !isempty(still); for k in still; known[k] = inits[k]; end; learned = true; end
        items = pop!(u.items); pop!(u.cur)
        if learned
            resize!(u.items[end], saved[1]); u.seq = saved[2]; u.memv = copy(saved[3])
            # what this pass made stays in the table and is never used
            continue
        end
        for (k, s) in enumerate(slots)
            s === nothing && continue
            if s[1] === :same; eqval(nexts[k], inits[k]) || giveup("exchanges arrays between turns")
            elseif s[1] === :ref
                nexts[k] isa ARef && nexts[k].arr == s[2] || giveup("exchanges arrays between turns")
                L.next[s[3]] = nexts[k].off
            else
                nexts[k] isa Poison && giveup(nexts[k].why)
                xs = flat(u, nexts[k]); length(xs) == length(s[3]) || giveup("a loop value that changes its type")
                L.next[s[3]] = xs
                for (x, t) in zip(xs, L.tys[s[3]]); u.nodes[x].ty === t || giveup("a loop value that changes its type"); end
            end
        end
        # The ways out, as events of this turn
        exits = Tuple{Int,Int,Cube,Int}[]
        L.items = items
        for (k, (a, t, eg, q)) in enumerate(out); push!(L.items, Item(:leave, eg, k, q)); end
        sort!(L.items; by=x -> x.seq)
        L.exits = length(out)
        if length(out) == 0; k = findfirst(it -> it.kind === :giveup, items); giveup(k === nothing ? "a loop with no way out" : items[k].what); end
        for w in L.writes
            l = curloop(u); L.before[w] = get(u.memv, (l, w), 0); u.memv[(l, w)] = L.before[w] + 1
            for x in u.cur; push!(u.loops[x].writes, w); end
        end
        item!(u, :loop, g, id)
        rest = g
        for (k, (a, t, _, _)) in enumerate(out)
            if k == length(out); push!(exits, (a, t, rest, 0))
            else
                w = push(u, Node(:which, Int[], (id, k), Bool, L.parent))
                push!(exits, (a, t, with(u, rest, w, true), w)); rest = with(u, rest, w, false)
            end
        end
        return exits
    end
    giveup("a loop that wasn't understood")
end
newphi!(u, L, T, init) = (push!(L.tys, T); push!(L.init, init); push!(L.next, 0); n = push(u, Node(:phi, Int[], (L.id, length(L.tys)), T, L.id)); push!(L.phi, n); n)
zeroof(T) = T === Bool ? false : T === Char ? '\0' : reinterpret(T, zero(uty(T)))
eqval(a::Sc, b::Sc) = a.id == b.id
eqval(a::Agg, b::Agg) = a.T === b.T && all(((x, y),) -> eqval(x, y), zip(a.parts, b.parts))
eqval(a::Arr, b::Arr) = a.id == b.id
eqval(a::ARef, b::ARef) = a.arr == b.arr && a.off == b.off
eqval(a::Obj, b::Obj) = a.x === b.x
eqval(a, b) = false

# ---------------------------------------------------------------- recursion
struct Recursive <: Exception; mi::Any; end
const RECUR = Dict{Any,Bool}()
"Does it call itself, directly or through others?"
function isrecursive(mi)
    get!(RECUR, mi) do
        seen = Set{Any}(); work = Any[mi]; first = true
        while !isempty(work)
            m = pop!(work); (m in seen) && continue; push!(seen, m); length(seen) > 60 && return false
            code = try; codeof(m)[1]; catch; continue; end
            for (i, st) in enumerate(code.ci.code)
                st isa Expr && st.head === :invoke || continue
                code.ci.ssavaluetypes[i] === Union{} && continue
                x = mitype(st); x == mi && return true; push!(work, x)
            end
        end
        false
    end
end
const READS = Any[Core.getfield, Core.memoryrefget, Core.memoryrefnew, Core.memoryrefoffset, Core.memoryref_isassigned, Core.:(===), Core.isa, Core.typeassert,
    Core.typeof, Core.tuple, Core.ifelse, Core.sizeof, Core.nfields, Core.isdefined, Core.throw, Core.throw_methoderror, Core.apply_type, Core.svec, Core.:(<:), Core.fieldtype]
# Functions of Base that build a text for an error. They write only to memory of their own.
texts(m) = m.name in (:string, :print_to_string, :_string, :LazyString, :lazy_str)
base(m) = m isa Method && parentmodule(m.module) in (Base, Core, Main.Base) && !(m.module === Main) || m isa Method && m.module in (Base, Core)
"What a statement writes that can be seen from outside, or `nothing`. What can't be followed counts as writing."
function writes(ci, i, name, seen)
    st = ci.code[i]; st isa Expr || return nothing
    if st.head === :foreigncall; return "$name calls C"
    elseif st.head === :invoke
        mi = mitype(st); m = mi.def
        base(m) && (ci.ssavaluetypes[i] === Union{} || texts(m)) && return nothing       # Base's own errors
        return writer(mi, seen)
    elseif st.head === :call
        f = resolve(st.args[1])
        f isa Core.IntrinsicFunction && return nameof(f) === :llvmcall || contains(string(nameof(f)), r"set|swap|replace|modify|fence") ? "$name writes through a pointer" : nothing
        any(x -> x === f, READS) || return f isa Core.Builtin ? "$name uses $(nameof(f))" : "$name calls what is known only while running"
    elseif !(st.head in (:new, :splatnew, :boundscheck, :static_parameter, :gc_preserve_begin, :gc_preserve_end, :meta, :loopinfo, :inbounds, :aliasscope, :popaliasscope, :leave, :pop_exception))
        return "$name has a statement $(st.head)"
    end
    nothing
end
"The rule for frames, on typed code: a block of calls may share a frame if no code that they can reach writes. Gives `nothing`, or what writes."
function writer(mi, seen=Set{Any}())
    mi in seen && return nothing; push!(seen, mi); length(seen) > 200 && return "too much code to follow"
    ci = try; codeof(mi)[1].ci; catch; return "$(mi.def.name) can't be read"; end
    for i in eachindex(ci.code); w = writes(ci, i, mi.def.name, seen); w === nothing || return w; end
    nothing
end

"A recursion is read like a loop: its variables are the function's arguments, and its turns are the calls."
function newrec!(u, mi, a, g)
    w = writer(mi); w === nothing || giveup("a recursion that writes, so its calls can't share a frame: $w")
    isempty(u.recof) || giveup("a recursion inside a recursion")
    curloop(u) == 0 && giveup("a recursion outside of a loop")
    code, rt = codeof(mi); isempty(code.heads) || giveup("a loop inside a recursion")
    for x in unique([it.what[1] for it in u.items[end] if it.kind === :store]); u.memv[(curloop(u), x)] = get(u.memv, (curloop(u), x), 0) + 1; end
    id = length(u.loops) + 1; L = Loop(id, curloop(u), g, DataType[], Int[], Int[], Int[], Item[], 1, Set{Int}(), false, Dict()); push!(u.loops, L)
    push!(u.cur, id); push!(u.items, Item[]); u.recof[mi] = id
    v = try
        params = Val[]
        for x in a
            if x isa Sc || x isa Agg
                xs = flat(u, x); any(y -> u.nodes[y].ty === Bool, xs) && giveup("a condition as an argument of a recursion")
                push!(params, build(tyofval(u, x), Int[newphi!(u, L, u.nodes[y].ty, y) for y in xs]))
            elseif x isa Obj || x isa Arr; push!(params, x)
            else; giveup("an argument of a recursion that isn't a number"); end
        end
        u.fixed[id] = (a, rt)
        inline(u, mi, code, params, Cube())
    finally
        delete!(u.recof, mi); pop!(u.cur); L.items = pop!(u.items)
    end
    isempty(L.writes) || giveup("a recursion that writes, so its calls can't share a frame")
    any(it -> it.kind === :loop, L.items) && giveup("a loop inside a recursion")
    isempty(L.calls) && giveup("a recursion that never calls itself")
    L.ret = flat(u, v); any(y -> u.nodes[y].ty === Bool, L.ret) && giveup("a recursion that answers with a condition")
    L.next = copy(L.calls[1][2])
    item!(u, :loop, g, id)
    outof(u, id, v)
end
function reccall(u, id, a, g)
    L = u.loops[id]; u.cur[end] == id || giveup("a recursion called from an inner loop"); a0, rt = u.fixed[id]; xs = Int[]
    for (x, y) in zip(a, a0)
        if y isa Obj || y isa Arr; eqval(x, y) || giveup("a recursion with another function or array")
        else; tyofval(u, x) === tyofval(u, y) || giveup("a recursion whose arguments change their type"); append!(xs, flat(u, x)); end
    end
    push!(L.calls, (g, xs)); j = length(L.calls)
    build(rt, Int[push(u, Node(:callres, Int[], (id, j, k), T, id)) for (k, T) in enumerate(leaves(rt))])
end

end
