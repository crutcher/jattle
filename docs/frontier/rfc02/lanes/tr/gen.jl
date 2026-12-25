# From operations to a block program: which loop becomes the lanes, what is uniform, affine or a column, what has to
# run in order, and which operations are fused.
module Gen
using ..Lower
import ..Lower: Prog, P, PLoop, isconst, cval, mk, num, inside
import ..Graph: Item, Cube, GiveUp, giveup

struct R; cls::Symbol; id::Int; end          # :s a number, :b a set of bits, :v a column, :p a column that may lie in an array
mutable struct Label; at::Int; end

"What has to run lane by lane: a cycle through the turn before, by values or through an array."
mutable struct Group
    nodes::Vector{Int}
    phis::Vector{Int}
    items::Vector{Item}
    mem::Bool
    done::Bool
    late::Bool                               # it ran after all events, so its numbers are those of the last lane
end

mutable struct G
    p::Prog
    names::Dict{String,Int}
    code::Vector{Vector{Any}}
    B::Int
    kind::Dict{Int,Symbol}
    step::Dict{Int,Int}
    masked::Set{Int}
    groups::Vector{Group}
    groupof::Dict{Int,Int}
    grouped::Set{Int}                        # items (by place) that run inside a group
    live::Set{Int}
    users::Dict{Int,Set{Any}}
    scopes::Vector{Dict{Int,R}}
    uses::Vector{Dict{Int,Int}}
    mode::Vector{Symbol}
    cur::Vector{Int}
    nreg::Int
    consts::Dict{UInt64,R}
    inputs::Dict{Any,R}
    spans::Vector{Tuple{Int,Int,Float64}}
    keep::Vector{Tuple{R,Int}}
    sites::Vector{Any}
    own::Set{Int}                            # arrays whose ranges are checked while running
    phireg::Dict{Int,R}
    outreg::Dict{Int,R}
    serialout::Dict{Int,R}
    eventsdone::Bool
    dirty::Bool
    base::Int                                # the scopes below serial code
    busy::Set{Int}                           # selects that are being made
    within::Vector{Set{Int}}                 # the operations of the branches that are being written
    begun::Set{Int}                          # the stores and inner loops, by place, that are written out, at least in part
    did::Set{Int}                            # and those that are written out in full
end
G(p, names, B) = G(p, names, [], B, Dict(), Dict(), Set(), [], Dict(), Set(), Set(), Dict(), [Dict()], [Dict()], [:uniform], [0], 0, Dict(), Dict(), [], [], [], Set(), Dict(), Dict(), Dict(), false, false, 0, Set(), [], Set(), Set())

node(g, i) = g.p.n[i]
loop(g, l) = g.p.loops[l]
new(g, cls) = R(cls, g.nreg += 1)
function out!(g, op, args...); push!(g.code, Any[op, args...]); length(g.code); end
find(g, i) = (for d in Iterators.reverse(g.scopes); r = get(d, i, nothing); r === nothing || return r; end; nothing)
note!(g, i, r) = (g.scopes[end][i] = r)
const CMPI = Dict(:slt => 0, :sle => 1, :eq => 2, :ne => 3, :ult => 4, :ule => 5)
const CMPF = Dict(:flt => 0, :fle => 1, :feq => 2, :fne => 3)
const CMPH = Dict(:hlt => 0, :hle => 1, :heq => 2, :hne => 3)
const FO = Dict(:fadd => 0, :fsub => 1, :fmul => 2)
const HO = Dict(:hadd => 0, :hsub => 1, :hmul => 2)
const IO_ = Dict(:add => 0, :sub => 1, :mul => 2, :and => 3, :or => 4, :xor => 5, :shl => 6, :lshr => 7, :ashr => 8)

# ---------------------------------------------------------------- what is needed at all
stores(items) = [it for it in items if it.kind === :store]
function liveness!(g)
    p = g.p; work = copy(p.outs); L = g.live; loops = Set{Int}()
    function useitems(l)
        l in loops && return; push!(loops, l)
        for it in loop(g, l).items
            it.kind === :loop && !effects(g, it.what) && continue
            append!(work, first.(it.guard))
            it.kind === :store && (push!(work, it.what[2]); append!(work, [v[2] for v in it.what[3]]))
            it.kind === :loop && useitems(it.what)
        end
        append!(work, callsuse(g, l)); append!(work, loop(g, l).ret)
    end
    useitems(p.top)
    while !isempty(work)
        i = pop!(work); i in L && continue; push!(L, i); x = node(g, i)
        append!(work, x.args)
        if x.op === :phi; l = loop(g, x.imm[1]); push!(work, l.init[x.imm[2]], l.next[x.imm[2]]); end
        if x.op === :out || x.op === :which
            l = x.op === :out ? x.imm : x.imm[1]
            append!(work, first.(loop(g, l).guard)); useitems(l)
        end
    end
    g.loops_live = loops
end
isrec(g, l) = !isempty(g.p.u.loops[l].calls)        # also when no call is left after what is known has been used
"What the calls of a recursion read: their conditions and arguments."
callsuse(g, l) = Int[x for (c, a, _) in loop(g, l).calls for x in [first.(c); a]]
effects(g, l) = any(it -> it.kind in (:store, :fail, :giveup) || it.kind === :loop && effects(g, it.what), loop(g, l).items)
# `loops_live` is kept beside the struct, since it is only a set of numbers
const LIVELOOPS = IdDict{Any,Set{Int}}()
Base.setproperty!(g::G, s::Symbol, v) = s === :loops_live ? (LIVELOOPS[g] = v) : setfield!(g, s, convert(fieldtype(G, s), v))
Base.getproperty(g::G, s::Symbol) = s === :loops_live ? LIVELOOPS[g] : getfield(g, s)

items(g, l) = [it for it in loop(g, l).items if it.kind !== :loop || it.what in g.loops_live]
outsof(g, l) = [i for i in g.live if node(g, i).op === :out && node(g, i).imm == l]
whichof(g, l) = [i for i in g.live if node(g, i).op === :which && node(g, i).imm[1] == l]
livephis(g, l) = [k for k in eachindex(loop(g, l).phi) if loop(g, l).phi[k] in g.live]

function usersof!(g)
    add(i, u) = push!(get!(g.users, i, Set{Any}()), u)
    for i in g.live
        x = node(g, i); foreach(a -> add(a, i), x.args)
        if x.op === :phi; l = loop(g, x.imm[1]); add(l.init[x.imm[2]], (:init, i)); add(l.next[x.imm[2]], (:next, i)); end
    end
    for l in g.loops_live, it in items(g, l)
        foreach(q -> add(q[1], (:item, it.seq)), it.guard)
        it.kind === :store && (add(it.what[2], (:item, it.seq)); foreach(v -> add(v[2], (:item, it.seq)), it.what[3]))
    end
    for l in g.loops_live; foreach(a -> add(a, (:call, l)), callsuse(g, l)); foreach(a -> add(a, (:call, l)), loop(g, l).ret); end
    for o in g.p.outs; add(o, (:result, o)); end
end

# ---------------------------------------------------------------- uniform, affine or a column
chain(g, s) = (c = Int[]; while s != 0; push!(c, s); s = g.p.u.loops[s].parent; end; c)
inmasked(g, s) = any(l -> l in g.masked && l != g.B, Iterators.takewhile(!=(g.B), chain(g, s)))
isU(g, i) = !inside(g.p, node(g, i).scope, g.B) || get(g.kind, i, :U) === :U
kindof(g, i) = g.B == 0 || !inside(g.p, node(g, i).scope, g.B) ? :U : get(g.kind, i, :U)
rank(k) = k === :U ? 0 : k === :A ? 1 : 2
writesB(g) = loop(g, g.B).writes

function kinds!(g)
    B = g.B; p = g.p; order = sort(collect(g.live))
    LB = loop(g, B)
    for l in g.loops_live; isrec(g, l) && inside(p, l, B) || continue; push!(g.masked, l); for k in livephis(g, l); g.kind[loop(g, l).phi[k]] = :V; end; end
    for i in order; node(g, i).op === :callres && (g.kind[i] = :V); end
    for k in livephis(g, B)
        f = LB.phi[k]; nx = node(g, LB.next[k]); s = 0
        if !node(g, f).bool && nx.op === :add && nx.args[1] == f && !inside(p, node(g, nx.args[2]).scope, B); s = nx.args[2]
        elseif !node(g, f).bool && nx.op === :add && nx.args[2] == f && !inside(p, node(g, nx.args[1]).scope, B); s = nx.args[1]
        elseif !node(g, f).bool && nx.op === :sub && nx.args[1] == f && !inside(p, node(g, nx.args[2]).scope, B); s = mk(p, :sub, [num(p, UInt64(0)), nx.args[2]]); end
        if s != 0; g.kind[f] = :A; g.step[f] = s; else g.kind[f] = :V; end
    end
    for round in 1:50
        changed = false
        function raise!(i, k, s=0)
            old = get(g.kind, i, :U)
            if k === :A && old === :A && g.step[i] != s; k = :V; end
            rank(k) > rank(old) || return
            g.kind[i] = k; k === :A && (g.step[i] = s); changed = true
        end
        for i in order
            x = node(g, i); inside(p, x.scope, B) || continue
            get(g.kind, i, :U) === :V && continue
            m = inmasked(g, x.scope)
            ks = [kindof(g, a) for a in x.args]
            allU = all(==(:U), ks)
            st(j) = ks[j] === :A ? g.step[x.args[j]] : num(p, UInt64(0))
            if x.op === :phi
                l, k = x.imm; l == B && continue
                a, b = loop(g, l).init[k], loop(g, l).next[k]; ka, kb = kindof(g, a), kindof(g, b)
                (ka === :V || kb === :V) && (raise!(i, :V); continue)
                (l in g.masked || m) && (ka === :A || kb === :A) && (raise!(i, :V); continue)
                if ka === :A; raise!(i, :A, g.step[a]); kb === :A && g.step[b] != g.step[a] && raise!(i, :V); kb === :U && b in keys(g.kind) && raise!(i, :V)
                elseif kb === :A; raise!(i, :V); end
            elseif x.op === :out
                l = x.imm; v = x.args[1]
                if l in g.masked; raise!(i, :V); elseif ks[1] === :A; m ? raise!(i, :V) : raise!(i, :A, g.step[v]); elseif ks[1] === :V; raise!(i, :V); end
            elseif x.op === :which; x.imm[1] in g.masked && raise!(i, :V)
            elseif x.op === :load; (!allU || x.imm[1] in writesB(g)) && raise!(i, :V)
            elseif allU; continue
            elseif m || x.bool; raise!(i, :V)
            elseif x.op === :add && !(:V in ks); raise!(i, :A, mk(p, :add, [st(1), st(2)]))
            elseif x.op === :sub && !(:V in ks); raise!(i, :A, mk(p, :sub, [st(1), st(2)]))
            elseif x.op === :mul && !(:V in ks) && ks != [:A, :A]; j = ks[1] === :A ? 1 : 2; raise!(i, :A, mk(p, :mul, [st(j), x.args[3-j]]))
            elseif x.op === :shl && ks == [:A, :U]; raise!(i, :A, mk(p, :shl, [st(1), x.args[2]]))
            else raise!(i, :V); end
        end
        for l in g.loops_live
            inside(p, l, B) && l != B && !(l in g.masked) || continue
            if any(q -> kindof(g, q[1]) !== :U, loop(g, l).guard) || any(it -> it.kind === :leave && any(q -> kindof(g, q[1]) !== :U, it.guard), loop(g, l).items)
                push!(g.masked, l); changed = true
            end
        end
        if !changed     # a value that starts affine and goes on uniform is neither
            for i in order
                x = node(g, i); x.op === :phi && x.imm[1] != B && get(g.kind, i, :U) === :A || continue
                kindof(g, loop(g, x.imm[1]).next[x.imm[2]]) === :U && raise!(i, :V)
            end
        end
        changed || return
    end
    giveup("kinds don't settle")
end

"A value as a sum: node => factor, and a constant."
function lin(g, i, c=1, d=Dict{Int,Int}(), k=Ref(0), depth=0)
    x = node(g, i)
    if x.op === :const; k[] += c * reinterpret(Int64, x.imm)
    elseif depth < 20 && x.op === :add; lin(g, x.args[1], c, d, k, depth + 1); lin(g, x.args[2], c, d, k, depth + 1)
    elseif depth < 20 && x.op === :sub; lin(g, x.args[1], c, d, k, depth + 1); lin(g, x.args[2], -c, d, k, depth + 1)
    elseif x.op === :mul && isconst(g.p, x.args[2]) && cval(g.p, x.args[2]) < 1 << 20; lin(g, x.args[1], c * Int(cval(g.p, x.args[2])), d, k, depth + 1)
    else d[i] = get(d, i, 0) + c; end
    d, k
end
function difference(g, a, b)
    d, k = lin(g, a); lin(g, b, -1, d, k)
    all(==(0), values(d)) ? k[] : nothing
end
sconst(g, i) = isconst(g.p, i) ? reinterpret(Int64, cval(g.p, i)) : nothing

allitems(g, l) = reduce(vcat, [it.kind === :loop ? [it; allitems(g, it.what)] : [it] for it in items(g, l)]; init=Item[])

"How the turns of B may meet in the arrays that they write. Gives the caps to check first, and the edges that force an order."
function conflicts!(g)
    B = g.B; caps = Any[]; edges = Tuple{Int,Int}[]        # (load, place of the store)
    direct = [it for it in items(g, B) if it.kind === :store]
    lastloop = maximum([it.seq for it in items(g, B) if it.kind === :loop]; init=0)
    all_ = [it for it in allitems(g, B) if it.kind === :store]
    ordered = Set{Int}()                                   # arrays whose stores go lane by lane
    for a in writesB(g)
        ss = [it for it in all_ if it.what[1] == a]; isempty(ss) && continue; ne, nc = length(edges), length(caps)
        ls = [i for i in g.live if node(g, i).op === :load && node(g, i).imm[1] == a && inside(g.p, node(g, i).scope, B)]
        early = any(it -> !(it in direct) || it.seq < lastloop, ss)
        if early
            for i in [[it.what[2] for it in ss]; [node(g, l).args[1] for l in ls]]
                kindof(g, i) === :V && giveup("scattered writes before the end of a turn")
            end
            push!(g.own, a); g.dirty = true; continue
        end
        for l in ls, it in ss
            x, y = node(g, l).args[1], it.what[2]; kx, ky = kindof(g, x), kindof(g, y)
            serial() = push!(edges, (l, it.seq))
            if kx === :V || ky === :V
                difference(g, x, y) == 0 && ky !== :V ? nothing : serial(); continue
            end
            if ky === :U; serial(); continue; end
            s = g.step[y]; c = sconst(g, s)
            if kx === :U; push!(caps, (:meet, y, s, x)); continue; end
            if g.step[x] != s; push!(g.own, a); continue; end
            d = difference(g, x, y)
            if d !== nothing && c !== nothing
                (d == 0 || (d > 0) == (c > 0) || d % c != 0) && continue
                k = abs(d ÷ c); k >= 8 ? push!(caps, (:const, k)) : serial()
            elseif c !== nothing && abs(c) == 1; push!(caps, (:ahead, y, x, c))
            elseif d == 0; continue
            else push!(g.own, a); end
        end
        for i in 1:length(ss), j in i+1:length(ss)
            x, y = ss[i].what[2], ss[j].what[2]; kx, ky = kindof(g, x), kindof(g, y)
            if kx === :A && ky === :A && g.step[x] == g.step[y]
                d = difference(g, x, y); c = sconst(g, g.step[x])
                d == 0 && continue
                d !== nothing && c !== nothing && ((d > 0) == (c > 0) || d % c != 0) && continue
                d !== nothing && c !== nothing ? push!(ordered, a) : push!(g.own, a)
            else push!(ordered, a); end
        end
        # If one load and one store have to go in order, all loads and stores of the array do.
        length(edges) > ne || continue
        resize!(edges, ne); resize!(caps, nc); delete!(g.own, a); delete!(ordered, a)
        for l in ls, it in ss; push!(edges, (l, it.seq)); end
    end
    caps, edges, ordered
end

"The cycles through the turn before."
function groups!(g, edges)
    B = g.B; p = g.p
    storeat = Dict(it.seq => it for it in items(g, B) if it.kind === :store)
    succ = Dict{Int,Vector{Int}}()
    function deps(i)
        i < 0 && (it = storeat[-i]; return [it.what[2]; [v[2] for v in it.what[3]]; first.(it.guard); [l for (l, s) in edges if s == -i]])
        x = node(g, i); inside(p, x.scope, B) || return Int[]
        r = copy(x.args)
        if x.op === :phi
            l, k = x.imm
            if l == B; kindof(g, i) === :A || push!(r, loop(g, l).next[k]); else push!(r, loop(g, l).init[k], loop(g, l).next[k]); append!(r, loopneeds(g, l)); end
        elseif x.op === :out || x.op === :which; append!(r, loopneeds(g, x.op === :out ? x.imm : x.imm[1]))
        elseif x.op === :load; append!(r, [-s for (l, s) in edges if l == i]); end
        r
    end
    index = Dict{Int,Int}(); low = Dict{Int,Int}(); stack = Int[]; on = Set{Int}(); n = 0
    function visit(v)
        index[v] = low[v] = (n += 1); push!(stack, v); push!(on, v)
        for w in deps(v)
            if !haskey(index, w); visit(w); low[v] = min(low[v], low[w]); elseif w in on; low[v] = min(low[v], index[w]); end
        end
        if low[v] == index[v]
            c = Int[]; while true; w = pop!(stack); delete!(on, w); push!(c, w); w == v && break; end
            # A cycle that only goes round an inner loop isn't one through the turn before.
            if (length(c) > 1 || v in deps(v)) && any(w -> w < 0 || node(g, w).op === :phi && node(g, w).imm[1] == B, c)
                for w in c
                    w > 0 && node(g, w).scope != B && giveup("an inner loop needs the turn before")
                    w > 0 && node(g, w).op in (:out, :which) && giveup("an inner loop needs the turn before")
                end
                ns = sort(filter(>(0), c)); its = [storeat[-w] for w in c if w < 0]
                push!(g.groups, Group(ns, [w for w in ns if node(g, w).op === :phi], its, !isempty(its), false, false))
                for w in ns; g.groupof[w] = length(g.groups); end; for it in its; push!(g.grouped, it.seq); end
            end
        end
    end
    for i in sort(collect(g.live)); inside(p, node(g, i).scope, B) && !haskey(index, i) && visit(i); end
    for s in keys(storeat); haskey(index, -s) || visit(-s); end
    # A value that is only handed on from the turn before
    for k in livephis(g, B)
        f = loop(g, B).phi[k]; kindof(g, f) === :V && !haskey(g.groupof, f) || continue
        push!(g.groups, Group([f], [f], Item[], false, false, false)); g.groupof[f] = length(g.groups)
    end
    # An event that depends on a group which stores has to stop that group at its lane.
    for (k, q) in enumerate(g.groups)
        q.mem || continue
        for it in items(g, B)
            it.kind in (:fail, :leave, :giveup, :store) && !(it.seq in g.grouped) || continue
            cone = Set{Int}(); work = first.(it.guard); hit = false
            while !isempty(work); i = pop!(work); i in cone && continue; push!(cone, i); inside(p, node(g, i).scope, B) || continue
                if get(g.groupof, i, 0) == k; hit = true; continue; end
                append!(work, filter(>(0), deps(i))); end
            hit && it.kind !== :store || continue
            for i in cone
                reaches(g, i, q.nodes, B) || continue
                haskey(g.groupof, i) && continue
                node(g, i).scope == B && !(node(g, i).op in (:out, :which)) || giveup("an inner loop needs the turn before")
                push!(q.nodes, i); g.groupof[i] = k
            end
            push!(q.items, it); push!(g.grouped, it.seq); sort!(q.nodes)
        end
    end
end
function reaches(g, i, set, B, seen=Set{Int}())
    i in set && return true; i in seen && return false; push!(seen, i)
    node(g, i).op === :phi && return false
    any(a -> reaches(g, a, set, B, seen), node(g, i).args)
end
function loopneeds(g, l)
    r = Int[]; append!(r, first.(loop(g, l).guard)); append!(r, callsuse(g, l))
    for it in items(g, l)
        append!(r, first.(it.guard)); it.kind === :store && (push!(r, it.what[2]); append!(r, [v[2] for v in it.what[3]])); it.kind === :loop && append!(r, loopneeds(g, it.what))
    end
    r
end

# ---------------------------------------------------------------- numbers
const SNAME = Dict(:band => "and", :bor => "or", :bxor => "xor", :bnot => "not", :b2i => "mov")
function constreg(g, x::UInt64); get!(() -> new(g, :s), g.consts, x); end
inputreg(g, x) = get!(() -> new(g, :s), g.inputs, (x.op, x.imm))

"The number `i` in a register: for all lanes, for lane 0 of an affine value, or in serial code for the lane at hand."
function sreg(g, i)
    x = node(g, i)
    x.op === :const && return constreg(g, x.imm)
    x.op in (:input, :dim) && return inputreg(g, x)
    if g.mode[end] === :serial && kindof(g, i) === :A && !any(d -> haskey(d, i), g.scopes[g.base+1:end])
        r = find(g, -i); d = new(g, :s)
        if r !== nothing; out!(g, "LDL", d, r); return note!(g, i, d); end
        r = find(g, i)               # its number for lane 0
        if r !== nothing; out!(g, "LNA", d, r, sreg(g, g.step[i])); return note!(g, i, d); end
        x.op in (:phi, :out) && error("an affine value isn't there in serial code")
        rs = [sreg(g, a) for a in x.args]; out!(g, string(x.op), d, rs...); return note!(g, i, d)
    end
    r = find(g, i)
    if r !== nothing
        r.cls === :s && return r
        g.mode[end] === :serial || error("a number for all lanes is a column: $(x.op)")
        d = new(g, :s); out!(g, r.cls === :b ? "LDB" : "LDL", d, r); return note!(g, i, d)
    end
    if g.mode[end] === :serial && kindof(g, i) !== :U && get(g.groupof, i, 0) != g.cur[end]
        error("a value from outside the serial part wasn't made: %$i $(x.op) $(x.args)")
    end
    d = new(g, :s)
    if x.op === :load
        inplace(g, x); a, off, esz, _, w = x.imm; out!(g, "LDS", d, a, sreg(g, x.args[1]), esz, off, w)
    elseif x.op in (:phi, :out, :which); error("no register for $(x.op) $(x.imm) in $(g.mode)")
    else
        rs = [sreg(g, a) for a in x.args]; out!(g, get(SNAME, x.op, string(x.op)), d, rs...)
    end
    if g.mode[end] === :serial && haskey(g.serialout, i); o = g.serialout[i]; out!(g, o.cls === :b ? "STB" : "STL", o, d); end
    note!(g, i, d)
end

# ---------------------------------------------------------------- columns
canfuse(g, i, ops) = node(g, i).op in ops && kindof(g, i) === :V && !haskey(g.groupof, i) && find(g, i) === nothing && get(g.uses[end], i, 0) == 1 && node(g, i).scope == g.cur[end]
"An operand: a number for all lanes if it is one, else a column; and the variant's bit."
operand(g, i) = kindof(g, i) === :U ? (sreg(g, i), true) : (col(g, i), false)
flags(fs) = sum((f ? 1 << (k - 1) : 0) for (k, f) in enumerate(fs); init=0)
fam(g, n) = g.names["v_" * n]
function vec!(g, name, at, i, args; into=nothing)
    os = [operand(g, a) for a in args]; K = flags(last.(os)); d = into === nothing ? new(g, :v) : into
    out!(g, fam(g, name) + at(K), d, first.(os)...); into === nothing ? note!(g, i, d) : d
end

"The operations below `i` as a chain: two operands, then (operation, operand) after operation."
function chainof(g, i, ops, left)
    x = node(g, i); a, b = x.args; o = ops[x.op]
    if left > 1
        canfuse(g, a, keys(ops)) && return (c = chainof(g, a, ops, left - 1); push!(c[2], (o, b)); c)
        canfuse(g, b, keys(ops)) && return (c = chainof(g, b, ops, left - 1); push!(c[2], (o == 1 ? 3 : o, a)); c)
    end
    ([a, b], Any[(o, 0)])
end

const DUP = Dict{Int,Any}()
packed(g) = :masked in g.mode || :arm in g.mode       # a lane's place in a column isn't its number
"Roughly, what an operation costs on a lane, in units of a simple one."
weight(x) = x.op in (:const, :input, :dim, :phi, :out, :which, :callres) ? 0 : x.op in (:sdiv, :udiv, :srem, :urem) ? 3 : x.op in (:mul, :load, :fsqrt) ? 2 : x.bool && x.op in (:band, :bor, :bxor, :bnot) ? 0.2 : 1
"""
Branches. All selects on the condition of `i` are made together. What only one side of them needs is run for the lanes that take that side,
if it costs more than moving its operands and results; otherwise everybody computes both sides.
"""
function arms!(g, i)
    c = node(g, i).args[1]; here_ = g.cur[end]; uniform = kindof(g, c) === :U
    good(j) = !(j in g.busy) && kindof(g, j) === :V && node(g, j).scope == here_ && !haskey(g.groupof, j) && find(g, j) === nothing
    S = [i]
    below_(j) = (seen = Set{Int}(); work = copy(node(g, j).args); while !isempty(work); a = pop!(work); a in seen && continue; push!(seen, a); node(g, a).op === :phi || append!(work, node(g, a).args); end; seen)
    down = Dict(i => below_(i))
    for j in sort(collect(keys(g.uses[end])))
        x = node(g, j); j != i && x.op === :select && x.args[1] == c && good(j) && (isempty(g.within) || j in g.within[end]) && ready(g, j) || continue
        d = below_(j); any(s -> s in d || j in down[s], S) && continue
        push!(S, j); down[j] = d
    end
    function cone(side)
        roots = unique([node(g, s).args[side] for s in S]); all_ = Set{Int}(); work = copy(roots)
        while !isempty(work); a = pop!(work); (a in all_ || !good(a) || node(g, a).op in (:phi, :out, :which, :callres)) && continue; push!(all_, a); append!(work, node(g, a).args); end
        in_ = Set{Int}()
        for a in sort(collect(all_); rev=true)
            all(u -> u isa Int && (u in in_ || u in S && count(==(a), node(g, u).args) == 1 && node(g, u).args[side] == a), g.users[a]) && push!(in_, a)
        end
        inputs = unique([a for n in in_ for a in node(g, n).args if !(a in in_)])
        outs = [s for s in S if node(g, s).args[side] in in_]
        w = sum(n -> weight(node(g, n)), in_; init=0.0)
        moved = length([a for a in inputs if kindof(g, a) !== :U]) + length(outs)
        (nodes=in_, inputs=inputs, outs=outs, costly=uniform ? w >= 1 : w > 2.5 * moved)
    end
    A = (cone(2), cone(3)); any(a -> a.costly, A) || return false
    union!(g.busy, S)
    # What the branches need from outside exists before them.
    m = uniform ? sreg(g, c) : bit(g, c)
    for (k, a) in enumerate(A), v in unique([a.inputs; [node(g, s).args[k+1] for s in S if !(node(g, s).args[k+1] in a.nodes)]])
        kindof(g, v) === :U ? sreg(g, v) : kindof(g, v) === :A ? col(g, v) : operand_(g, v)
    end
    ds = Dict{Int,R}(s => new(g, :v) for s in S)
    if uniform
        for (side, want) in ((2, 1), (3, 0))
            at = out!(g, "UIF", m, want, 0); push!(g.scopes, Dict()); push!(g.within, A[side-1].nodes)
            for s in S; (r, one) = operand(g, node(g, s).args[side]); out!(g, fam(g, one ? "splat" : "copy"), ds[s], r); end
            pop!(g.within); pop!(g.scopes); patch!(g, at, 4, here(g)); push!(g.spans, (at, here(g) - 1, 0.5))
        end
    else
        # The costlier side first: if everybody takes it, nothing else happens. A cheap side is made for all, and kept where it is wanted.
        for (side, want) in (A[1].costly ? ((2, 1), (3, 0)) : ((3, 0), (2, 1)))
            a = A[side-1]
            idx = new(g, :v); at = out!(g, "ARM", 0, m, want, 0, idx)
            push!(g.scopes, Dict()); push!(g.mode, a.costly ? :arm : g.mode[end]); push!(g.cur, here_); push!(g.uses, g.uses[end]); push!(g.within, a.nodes)
            for s in S; (r, one) = operand(g, node(g, s).args[side]); out!(g, "SCAT", ds[s], r, idx, one ? 1 : 0); end
            patch!(g, at, 5, here(g)); pop_!(g); pop!(g.within)
            moved = R[]
            others = [node(g, s).args[side] for s in S if !(node(g, s).args[side] in a.nodes)]
            if a.costly
                for v in unique([a.inputs; others])
                    kindof(g, v) === :U && continue
                    r = kindof(g, v) === :A ? find(g, -v) : find(g, v); r in moved || push!(moved, r)
                end
                # And what was planned for this branch, but had to be made before it: every column that the code reads and that is older than the branch.
                for q in at+1:here(g)-1, (k, r) in enumerate(g.code[q])
                    r isa R && r.cls in (:v, :p, :b) && r.id < idx.id && !(k == 2 && g.code[q][1] == "SCAT") && !(r in moved) && push!(moved, r)
                end
                for r in moved; spare = new(g, r.cls === :b ? :b : :v); out!(g, r.cls === :b ? "PKB" : "PK", r, spare); push!(g.keep, (spare, at)); end
            end
            patch!(g, at, 2, here(g)); push!(g.spans, (at, here(g) - 1, 0.5)); push!(g.keep, (idx, here(g) - 1))
        end
    end
    for s in S; note!(g, s, ds[s]); delete!(g.busy, s); end
    true
end

function col(g, i; into=nothing)
    x = node(g, i)
    r = find(g, i)
    if r !== nothing && r.cls in (:v, :p); into === nothing && return r; out!(g, fam(g, "copy"), into, r); return into; end
    k = kindof(g, i)
    if k === :V && x.op === :select && !haskey(g.groupof, i) && x.scope == g.cur[end] && arms!(g, i)
        r = find(g, i); into === nothing && return r
        out!(g, fam(g, "copy"), into, r); return into
    end
    if k === :U; s = sreg(g, i); d = new(g, :v); out!(g, fam(g, "splat"), d, s); return d; end
    if k === :A
        key = -i; r = find(g, key); r === nothing || return r
        d = new(g, :v); out!(g, fam(g, "iota"), d, sreg(g, i), sreg(g, g.step[i])); return note!(g, key, d)
    end
    :arm in g.mode && inside(g.p, x.scope, g.B) && haskey(g.groupof, i) && error("a serial value inside a branch")
    if haskey(g.groupof, i); group!(g, g.groupof[i]); r = find(g, i); r === nothing && error("a serial value has no column: %$i $(x.op)"); return r; end
    op = x.op; haskey(ENV, "DUP") && push!(get!(DUP, i, []), (copy(g.mode), length(g.code), g.cur[end], x.scope))
    if op === :load
        inplace(g, x); a, off, esz, _, w = x.imm; j = x.args[1]; kj = kindof(g, j); kj === :A && packed(g) && (kj = :V)
        if kj === :V; c = col(g, j)
            a in g.own && (kindof(g, j) === :V ? giveup("scattered loads from an array that a turn writes early") : out!(g, "OWN", a, sreg(g, j), kindof(g, j) === :A ? sreg(g, g.step[j]) : constreg(g, UInt64(0)), 0))
            d = new(g, :v); out!(g, "LDG", d, a, c, esz, off, w)
        else
            base = sreg(g, j); st = kj === :A ? sreg(g, g.step[j]) : constreg(g, UInt64(0))
            a in g.own && out!(g, "OWN", a, base, st, 0)
            aim = w == 8 && esz == 8 && kj === :A && sconst(g, g.step[j]) == 1 && !(a in writesB(g)) && !packed(g)
            d = new(g, aim ? :p : :v); out!(g, "LDC", d, a, base, st, esz | w << 16, off | (aim ? 1 << 31 : 0))
        end
        return note!(g, i, d)
    elseif op === :b2i; b = bit(g, x.args[1]); d = into === nothing ? new(g, :v) : into; out!(g, fam(g, "b2v"), d, b); return into === nothing ? note!(g, i, d) : d
    elseif op === :select
        c, a, b = x.args; y = node(g, c)
        if canfuse(g, c, keys(CMPF)); return vec!(g, "sf", K -> CMPF[y.op] * 16 + K, i, [y.args; a; b]; into)
        elseif canfuse(g, c, keys(CMPI)); return vec!(g, "si", K -> CMPI[y.op] * 16 + K, i, [y.args; a; b]; into); end
        m = bit(g, c); (ra, fa), (rb, fb) = operand(g, a), operand(g, b); d = into === nothing ? new(g, :v) : into
        out!(g, fam(g, "sel") + flags([fa, fb]), d, ra, rb, m); return into === nothing ? note!(g, i, d) : d
    elseif haskey(FO, op) || haskey(HO, op)
        single = haskey(HO, op); ops = single ? HO : FO; a, b = x.args
        if !single && canfuse(g, a, keys(ops)) && canfuse(g, b, keys(ops))
            y, w = node(g, a), node(g, b)
            return vec!(g, "f22", K -> ((ops[y.op] * 3 + ops[op]) * 3 + ops[w.op]) * 16 + K, i, [y.args; w.args]; into)
        end
        s, c = chainof(g, i, ops, single ? 2 : 3); o = [q[1] for q in c]; as = [s; [q[2] for q in c[2:end]]]
        length(o) == 3 && return vec!(g, "f4", K -> ((o[1] * 4 + o[2]) * 4 + o[3]) * 16 + K, i, as; into)
        length(o) == 2 && return vec!(g, single ? "h3" : "f3", K -> (o[1] * 4 + o[2]) * 8 + K, i, as; into)
        return vec!(g, single ? "h2" : "f2", K -> o[1] * 3 + K, i, as; into)
    elseif op in (:fdiv, :hdiv); return vec!(g, op === :fdiv ? "f2" : "h2", K -> 12 + K, i, x.args; into)
    elseif op in (:fma, :hma)
        a, b, c = x.args
        if op === :fma
            canfuse(g, a, (:fma,)) && !canfuse(g, b, (:fma,)) && ((a, b) = (b, a))
            if canfuse(g, b, (:fma,)) && kindof(g, a) !== :U
                y = node(g, b).args; kindof(g, y[1]) === :U && (y = [y[2], y[1], y[3]])
                kindof(g, y[1]) !== :U && return vec!(g, "fma2", K -> K >> 2, i, [a; y; c]; into)
            end
        end
        return vec!(g, string(op), K -> K, i, [a, b, c]; into)
    elseif haskey(IO_, op)
        a, b = x.args; o = IO_[op]
        if canfuse(g, a, keys(IO_)); y = node(g, a); return vec!(g, "i3", K -> (IO_[y.op] * 9 + o) * 8 + K, i, [y.args; b]; into)
        elseif canfuse(g, b, keys(IO_)); y = node(g, b); return vec!(g, "i3r", K -> (IO_[y.op] * 9 + o) * 8 + K, i, [a; y.args]; into); end
        return vec!(g, "i2", K -> o * 3 + K, i, [a, b]; into)
    elseif op in (:fmin, :fmax) && any(a -> canfuse(g, a, keys(MO)), x.args)
        a, b = x.args; m = op === :fmin ? 0 : 1
        if canfuse(g, b, keys(MO)); y = node(g, b); return vec!(g, "m3r", K -> (MO[y.op] * 2 + m) * 8 + K, i, [a; y.args]; into); end
        y = node(g, a); return vec!(g, "m3", K -> (MO[y.op] * 2 + m) * 8 + K, i, [y.args; b]; into)
    elseif op in (:sdiv, :udiv, :srem, :urem, :fmin, :fmax, :hmin, :hmax); return vec!(g, string(op), K -> K, i, x.args; into)
    elseif op in (:fcopysign, :hcopysign); return vec!(g, op === :fcopysign ? "copysign" : "hcopysign", K -> K, i, x.args; into)
    elseif op in (:phi, :out); error("no column for $(op) $(x.imm)")
    end
    s = string(op); s in ("fneg", "fabs", "fsqrt", "ffloor", "fceil", "ftrunc", "frint") && (s = s[2:end])
    c = col(g, x.args[1]); d = into === nothing ? new(g, :v) : into; out!(g, fam(g, s), d, c); into === nothing ? note!(g, i, d) : d
end

function bit(g, i)
    x = node(g, i); r = find(g, i); r !== nothing && r.cls === :b && return r
    if kindof(g, i) === :U; s = sreg(g, i); d = new(g, :b); out!(g, "BFILL", d, s); return d; end
    if haskey(g.groupof, i); group!(g, g.groupof[i]); r = find(g, i); r === nothing && error("a serial condition has no bits"); return r; end
    op = x.op
    make(name, at, args) = (os = [operand(g, a) for a in args]; d = new(g, :b); out!(g, fam(g, name) + at(flags(last.(os))), d, first.(os)...); note!(g, i, d))
    if haskey(CMPF, op)
        a, b = x.args
        canfuse(g, a, keys(FO)) && (y = node(g, a); return make("cf3", K -> (CMPF[op] * 3 + FO[y.op]) * 8 + K, [y.args; b]))
        return make("cf2", K -> CMPF[op] * 3 + K, x.args)
    elseif haskey(CMPH, op); return make("ch2", K -> CMPH[op] * 3 + K, x.args)
    elseif haskey(CMPI, op); return make("ci2", K -> CMPI[op] * 3 + K, x.args)
    elseif op in (:band, :bor, :bxor)
        a, b = x.args
        if op === :band
            un(j) = node(g, j).op === :bnot && find(g, j) === nothing && get(g.uses[end], j, 0) == 1 ? (node(g, j).args[1], 1) : (j, 0)
            for T in (CMPF, CMPH), (s, t) in ((a, b), (b, a)); (w, N) = un(t)
                canfuse(g, s, keys(T)) && canfuse(g, w, keys(T)) && T[node(g, s).op] < 3 && T[node(g, w).op] < 3 || continue
                return make(T === CMPF ? "cff" : "chh", K -> ((T[node(g, s).op] * 3 + T[node(g, w).op]) * 2 + N) * 16 + K, [node(g, s).args; node(g, w).args])
            end
        end
        if op === :band && node(g, b).op === :bnot && find(g, b) === nothing; m, n = bit(g, a), bit(g, node(g, b).args[1]); d = new(g, :b); out!(g, "BANDN", d, m, n); return note!(g, i, d); end
        if op === :band && node(g, a).op === :bnot && find(g, a) === nothing; m, n = bit(g, b), bit(g, node(g, a).args[1]); d = new(g, :b); out!(g, "BANDN", d, m, n); return note!(g, i, d); end
        m, n = bit(g, a), bit(g, b); d = new(g, :b); out!(g, op === :band ? "BAND" : op === :bor ? "BOR" : "BXOR", d, m, n); return note!(g, i, d)
    elseif op === :bnot; m = bit(g, x.args[1]); d = new(g, :b); out!(g, "BNOT", d, m); return note!(g, i, d)
    elseif op in (:sadd_o, :ssub_o, :smul_o, :uadd_o, :usub_o, :umul_o)
        o = findfirst(==(op), (:sadd_o, :ssub_o, :smul_o, :uadd_o, :usub_o, :umul_o)) - 1; return make("over", K -> o * 3 + K, x.args)
    end
    error("no bits for $op $(x.imm)")
end
"The value in the form that it has: a number, a column or bits."
value(g, i) = kindof(g, i) === :U || g.mode[end] in (:uniform, :serial) ? sreg(g, i) : node(g, i).bool ? bit(g, i) : kindof(g, i) === :A ? sreg(g, i) : col(g, i)

# ---------------------------------------------------------------- use counts in one turn
function counts(g, l)
    c = Dict{Int,Int}(); seen = Set{Int}()
    function go(i, w=1)
        c[i] = get(c, i, 0) + w; i in seen && return; push!(seen, i)
        x = node(g, i); x.scope == l && x.op !== :phi && !(x.op in (:out, :which)) && foreach(go, x.args)
    end
    for it in items(g, l)
        foreach(q -> go(q[1]), it.guard)
        it.kind === :store && (go(it.what[2]); foreach(v -> go(v[2]), it.what[3]))
        if it.kind === :loop; foreach(i -> go(i, 2), needs(g, it.what)); for k in livephis(g, it.what); go(loop(g, it.what).init[k], 2); end; end
    end
    for k in livephis(g, l); go(loop(g, l).next[k]); end; foreach(i -> go(i, 2), callsuse(g, l))
    for o in outsof(g, l); go(node(g, o).args[1], 2); end
    for q in g.groups; for n in q.nodes, a in node(g, n).args; get(g.groupof, a, 0) == 0 && go(a, 2); end; end
    c
end
"What the loop `l` uses from outside."
function needs(g, l)
    r = Set{Int}(); seen = Set{Int}()
    function go(i)
        i in seen && return; push!(seen, i); x = node(g, i)
        if inside(g.p, x.scope, l); x.op === :phi || foreach(go, x.args); elseif x.op !== :const; push!(r, i); end
    end
    function loop_(m)
        for it in items(g, m)
            foreach(q -> go(q[1]), it.guard); it.kind === :store && (go(it.what[2]); foreach(v -> go(v[2]), it.what[3]))
            it.kind === :loop && (for k in livephis(g, it.what); go(loop(g, it.what).init[k]); end; loop_(it.what))
        end
        for k in livephis(g, m); go(loop(g, m).next[k]); end; foreach(go, callsuse(g, m))
        for o in outsof(g, m); go(node(g, o).args[1]); end
    end
    loop_(l); sort(collect(r))
end

# ---------------------------------------------------------------- loops
patch!(g, at, k, l) = (g.code[at][k] = Label(l))
here(g) = length(g.code) + 1
push_!(g, mode, l) = (push!(g.scopes, Dict()); push!(g.mode, mode); push!(g.cur, l); push!(g.uses, mode === :serial ? Dict{Int,Int}() : counts(g, l)))
pop_!(g) = (pop!(g.scopes); pop!(g.mode); pop!(g.cur); pop!(g.uses))
site!(g, what) = (push!(g.sites, what); length(g.sites) - 1)
isleave(it) = it.kind === :leave
what(g, it) = isleave(it) ? it.what : site!(g, (it.kind, it.what))

"Runs `f` only if all these conditions, which are numbers, hold."
function when(f, g, lits)
    rs = [sreg(g, i) for (i, _) in lits]         # all of them before the first jump: a jump could skip one that is used later
    at = [out!(g, "UIF", r, want ? 1 : 0, 0) for (r, (_, want)) in zip(rs, lits)]
    isempty(at) && return f()
    push!(g.scopes, Dict()); f(); pop!(g.scopes)
    for a in at; patch!(g, a, 4, here(g)); end
end
split_(g, c) = ([q for q in c if kindof(g, q[1]) === :U], [q for q in c if kindof(g, q[1]) !== :U])
function allbits(g, lits)
    length(lits) == 1 && return (bit(g, lits[1][1]), lits[1][2])
    pos = [q for q in lits if q[2]]; neg = [q for q in lits if !q[2]]
    acc = isempty(pos) ? nothing : bit(g, pos[1][1])
    for q in pos[min(2, end + 1):end]; d = new(g, :b); out!(g, "BAND", d, acc, bit(g, q[1])); acc = d; end
    if acc === nothing; acc = new(g, :b); out!(g, "BNOT", acc, bit(g, neg[1][1])); neg = neg[2:end]; end
    for q in neg; m = bit(g, q[1]); d = new(g, :b); out!(g, "BANDN", d, acc, m); acc = d; end
    (acc, true)
end

"Loads that see the memory before a store that is about to happen: `vers` gives the version that each array still has."
versions(its) = (d = Dict{Int,Int}(); for it in its; d[it.what[1]] = max(get(d, it.what[1], 0), it.what[5]); end; d)
function loadsbefore!(g, vers)
    for i in sort(collect(keys(g.uses[end])))
        x = node(g, i)
        x.op === :load && haskey(vers, x.imm[1]) && x.imm[4][2] <= vers[x.imm[1]] && x.scope == g.cur[end] && find(g, i) === nothing && !haskey(g.groupof, i) && ready(g, i) && value(g, i)
    end
end
"Can it be made now, or does it wait for an inner loop?"
function ready(g, i, seen=Set{Int}())
    i in seen && return true; push!(seen, i)
    find(g, i) === nothing || return true
    x = node(g, i); x.op === :callres && return false; x.op in (:out, :which, :phi) && return !inside(g.p, x.scope, g.cur[end]) && x.op !== :phi && false
    all(a -> ready(g, a, seen), x.args)
end

"A load belongs after the stores and inner loops that come before it in its turn, and before all others. If the program would put it elsewhere, refuse."
function inplace(g, x)
    a = x.imm[1]; l, v = x.imm[4]; haskey(g.p.loops, l) || return
    for it in loop(g, l).items
        at = it.kind === :store && it.what[1] == a ? it.what[5] : it.kind === :loop && haskey(g.p.loops, it.what) ? get(loop(g, it.what).before, a, nothing) : nothing
        at === nothing && continue; it.kind === :loop && !(it.what in g.loops_live) && continue
        at < v && !(it.seq in g.did) && giveup("a load that waits for a store")
        at >= v && it.seq in g.begun && giveup("a load that comes after a later store")
    end
end

"Lays the stores down: at the end of a turn, or before an inner loop."
function commit!(g, its)
    isempty(its) && return
    mode = g.mode[end]
    # A group in order that may end the block says which lanes store at all, so it has to come first.
    mode in (:lanes, :masked) && any(q -> q.mem && !q.done && any(it -> it.kind !== :store, q.items), g.groups) && giveup("a store that waits for steps in order which may end the loop")
    for it in its; foreach(v -> value(g, v[2]), it.what[3]); value(g, it.what[2]); foreach(q -> value(g, q[1]), it.guard); end
    mode === :serial || loadsbefore!(g, versions(its))
    for it in its
        a, idx, vs, esz, _ = it.what; push!(g.begun, it.seq); push!(g.did, it.seq)
        if mode === :uniform || mode === :serial
            when(g, it.guard) do
                for (b, v, w) in vs; mode === :uniform ? out!(g, "STS", sreg(g, v), a, sreg(g, idx), esz | w << 16, b) : out!(g, "SSTS", sreg(g, v), a, sreg(g, idx), esz | w << 16, b, 0, it.seq); end
            end
            continue
        end
        us, ls = split_(g, it.guard)
        when(g, us) do
            m = isempty(ls) ? 0 : (q = allbits(g, ls); q[2] ? q[1] : (d = new(g, :b); out!(g, "BNOT", d, q[1]); d))
            k = kindof(g, idx); k === :A && :masked in g.mode && !(a in g.own) && (k = :V)
            for (b, v, w) in vs
                (r, one) = operand(g, v)
                if k === :V; c = col(g, idx); out!(g, "NOP", m); out!(g, "STG", r, a, c, 0, esz | w << 16, b | (one ? 1 << 31 : 0), it.seq)
                else
                    base = sreg(g, idx); st = k === :A ? sreg(g, g.step[idx]) : constreg(g, UInt64(0))
                    a in g.own && mode !== :block && out!(g, "OWN", a, base, st, 1)
                    out!(g, "NOP", m); out!(g, "STC", r, a, base, st, esz | w << 16, b | (one ? 1 << 31 : 0), it.seq)
                end
            end
        end
    end
end

"New values of a loop's variables, all at once."
function latch!(g, l, ks)
    L = loop(g, l); rs = R[]; mode = g.mode[end]
    for k in ks; v = L.next[k]; f = g.phireg[L.phi[k]]; push!(rs, f.cls === :s ? sreg(g, v) : f.cls === :b ? bit(g, v) : col(g, v)); end
    regs = Set(g.phireg[L.phi[k]] for k in ks)
    tmp = Dict{Int,R}()
    # A value that is itself a variable of the loop, or that two variables take, is copied first.
    for (j, k) in enumerate(ks)
        f = g.phireg[L.phi[k]]; r = rs[j]; r == f && continue
        plain = f.cls === :v && r.cls === :v && !(r in regs) && count(==(r), rs) == 1 && haskey(g.scopes[end], L.next[k]) && g.scopes[end][L.next[k]] == r
        plain && continue
        if f.cls === :s && !(r in regs); tmp[j] = r; continue; end
        d = new(g, f.cls); out!(g, f.cls === :s ? "mov" : f.cls === :b ? "BOR" : fam(g, "copy"), d, r, f.cls === :b ? r : 0); tmp[j] = d
    end
    for (j, k) in enumerate(ks)
        f = g.phireg[L.phi[k]]; r = rs[j]; r == f && continue
        if f.cls === :s; out!(g, "mov", f, get(tmp, j, r))
        elseif f.cls === :b; q = get(tmp, j, r); out!(g, "BOR", f, q, q)
        else out!(g, "SWAP", f, get(tmp, j, r)); end
    end
end

function phis!(g, l)
    L = loop(g, l); ks = livephis(g, l)
    for k in ks
        f = L.phi[k]; v = L.init[k]; kd = kindof(g, f)
        if kd !== :V || g.mode[end] === :uniform; d = new(g, :s); out!(g, "mov", d, sreg(g, v))
        elseif node(g, f).bool; d = new(g, :b); m = bit(g, v); out!(g, "BOR", d, m, m)
        else; d = new(g, :v); (r, one) = operand(g, v); out!(g, fam(g, one ? "splat" : "copy"), d, r); end
        g.phireg[f] = d
    end
    ks
end
"Does a counter alone decide when the loop ends?"
function counted(g, l)
    L = loop(g, l); ls = [it for it in L.items if it.kind === :leave]
    all(ls) do it
        length(it.guard) == 1 || return false
        x = node(g, it.guard[1][1]); haskey(CMPI, x.op) || return false
        any(((x.args[1], x.args[2]), (x.args[2], x.args[1]))) do (a, b)
            inside(g.p, node(g, b).scope, l) && return false
            d, _ = lin(g, a); ks = collect(keys(d)); f = [k for k in ks if node(g, k).op === :phi && node(g, k).imm[1] == l]
            length(f) == 1 && all(k -> k == f[1] || !inside(g.p, node(g, k).scope, l), ks) || return false
            n = node(g, L.next[node(g, f[1]).imm[2]]); n.op in (:add, :sub) && any(z -> z != f[1] && !inside(g.p, node(g, z).scope, l), n.args)
        end
    end
end
trip(g, l) = begin
    L = loop(g, l)
    for it in L.items
        it.kind === :leave && length(it.guard) == 1 || continue
        x = node(g, it.guard[1][1]); x.op in (:eq, :ne, :slt, :sle) || continue
        for (a, b) in ((x.args[1], x.args[2]), (x.args[2], x.args[1]))
            y = node(g, a); y.op === :phi && y.imm[1] == l && isconst(g.p, b) && isconst(g.p, L.init[y.imm[2]]) || continue
            d = abs(reinterpret(Int64, cval(g.p, b)) - reinterpret(Int64, cval(g.p, L.init[y.imm[2]]))) + 1
            d < 2^20 && return float(d)
        end
    end
    counted(g, l) ? 64.0 : 12.0
end

outer!(g, l) = for i in needs(g, l)      # what the loop needs from outside is made before it
    x = node(g, i); find(g, i) === nothing || (x.op in (:phi, :out, :which) && continue)
    kindof(g, i) === :A && l in g.masked ? col(g, i) : value(g, i)
end

function loop!(g, l)
    q = placeof(g, l); loop_!(g, l); push!(g.begun, q); push!(g.did, q)
end
function loop_!(g, l)
    L = loop(g, l)
    l == g.B && return block!(g, l)
    isrec(g, l) && return rec!(g, l)
    us, vs = split_(g, L.guard)
    if g.mode[end] !== :uniform && l in g.masked; return masked!(g, l, us, vs); end
    # The variables live on after the loop, so they are made outside the condition.
    before = g.scopes[end]
    names = [(i, g.outreg) for i in outsof(g, l)]
    which = isempty(whichof(g, l)) ? 0 : new(g, :s)
    results = Dict{Int,R}()
    when(g, us) do
        outer!(g, l); push!(g.begun, placeof(g, l)); ks = phis!(g, l)
        at = out!(g, "ULOOP", 0, placeof(g, l)); mode = g.mode[end] === :uniform ? :uniform : :lanes
        push_!(g, mode, l)
        for k in ks; note!(g, L.phi[k], g.phireg[L.phi[k]]); end
        turn!(g, l, which)
        latch!(g, l, ks)
        for i in outsof(g, l)
            v = node(g, i).args[1]; r = find(g, v)
            r === nothing && (r = kindof(g, v) === :V ? error("a loop's result wasn't made") : sreg(g, v)); results[i] = r
        end
        pop_!(g); patch!(g, at, 2, here(g)); push!(g.spans, (at, here(g) - 1, trip(g, l)))
    end
    for (i, r) in results; before[i] = r; push!(g.keep, (r, here(g))); end
    for i in whichof(g, l); k = node(g, i).imm[2]; d = new(g, :s); out!(g, "eq", d, which, constreg(g, UInt64(k))); before[i] = d; end
end

"One turn: its events, stores and inner loops, in order."
function turn!(g, l, which; caps=nothing, whichbits=Dict(), captures=Dict())
    mode = g.mode[end]; pending = Item[]
    function results()       # what the code after the loop may ask for has to exist before anybody leaves
        for i in outsof(g, l); v = node(g, i).args[1]; find(g, v) === nothing && ready(g, v) && !haskey(g.groupof, v) && value(g, v); end
    end
    for it in items(g, l)
        it.seq in g.grouped && mode === :block && continue
        if it.kind === :store; push!(pending, it)
        elseif it.kind === :loop
            if !isempty(pending); commit!(g, pending); pending = Item[]; end
            if effects(g, it.what); loadsbefore!(g, loop(g, it.what).before); end
            loop!(g, it.what)
        elseif mode === :uniform
            isleave(it) && (results(); isempty(pending) || (commit!(g, pending); pending = Item[]))
            for q in it.guard; sreg(g, q[1]); end
            if !isleave(it) && !isempty(pending); commit!(g, pending); pending = Item[]; end
            when(g, it.guard) do
                isleave(it) ? out!(g, "LEAVES", 0, 0, it.what, which) : out!(g, "FAILS", 0, 0, what(g, it))
            end
        else
            us, vs = split_(g, it.guard)
            if mode === :block && l == g.B
                haskey(caps, it.seq) && continue
                foreach(q -> bit(g, q[1]), vs)
                when(g, us) do; (m, want) = isempty(vs) ? (0, true) : allbits(g, vs); out!(g, "EVB", m, want ? 1 : 0, isleave(it) ? 0 : 1, what(g, it), it.seq); end
            elseif isleave(it) && mode === :lanes
                results(); isempty(pending) || (commit!(g, pending); pending = Item[])
                foreach(q -> sreg(g, q[1]), us)
                when(g, us) do; out!(g, "LEAVES", 0, 0, it.what, which); end
            elseif isleave(it)
                results(); isempty(pending) || (commit!(g, pending); pending = Item[])
                foreach(q -> value(g, q[1]), it.guard)
                when(g, us) do
                    (m, want) = isempty(vs) ? (0, true) : allbits(g, vs)
                    at = out!(g, "LVB", m, want ? 1 : 0, 0)
                    for (i, d) in captures
                        v = node(g, i).args[1]; r = find(g, v); c = node(g, v)
                        if r === nothing; (c.op === :const || kindof(g, v) === :U && ready(g, v)) || continue; r = sreg(g, v); end
                        if d.cls === :b && r.cls === :s; b = new(g, :b); insert!(g.code, at, Any["BFILL", b, r]); at += 1; r = b; end
                        out!(g, r.cls === :s ? "CAPS" : r.cls === :b ? "CAPB" : "CAPV", d, r)
                    end
                    haskey(whichbits, it.what) && out!(g, "CAPK", whichbits[it.what], whichbits[it.what])
                    patch!(g, at, 4, here(g))
                end
            else
                isempty(pending) || (commit!(g, pending); pending = Item[])
                foreach(q -> value(g, q[1]), it.guard)
                when(g, us) do
                    if length(vs) == 1 && mode === :lanes && affine(g, vs[1]) !== nothing; eva!(g, it, vs[1])
                    else (m, want) = isempty(vs) ? (0, true) : allbits(g, vs); out!(g, "EVB", m, want ? 1 : 0, 1, what(g, it), it.seq); end
                end
            end
        end
    end
    mode === :block ? pending : (commit!(g, pending); Item[])
end

"A test of an affine integer against a number for all lanes, as (operation, value, limit, want)."
function affine(g, lit)
    x = node(g, lit[1]); haskey(CMPI, x.op) || return nothing
    a, b = x.args; want = lit[2]
    kindof(g, a) === :A && kindof(g, b) === :U && return (x.op, a, b, want)
    if kindof(g, a) === :U && kindof(g, b) === :A
        x.op in (:eq, :ne) && return (x.op, b, a, want)
        return (Dict(:slt => :sle, :sle => :slt, :ult => :ule, :ule => :ult)[x.op], b, a, !want)
    end
    nothing
end
function eva!(g, it, lit)
    op, a, b, want = affine(g, lit)
    out!(g, "EVA", string(op), sreg(g, a), sreg(g, g.step[a]), sreg(g, b), (want ? 1 : 0) | (isleave(it) ? 0 : 2), what(g, it), it.seq)
end

function masked!(g, l, us, vs)
    L = loop(g, l)
    foreach(q -> bit(g, q[1]), vs); outer!(g, l); push!(g.begun, placeof(g, l))
    caps = Dict{Int,R}(); bits = Dict{Int,R}(); before = g.scopes[end]
    for i in outsof(g, l); d = new(g, node(g, i).bool ? :b : :v); caps[i] = d; push!(g.keep, (d, here(g))); node(g, i).bool && out!(g, "CLRB", d); end
    for i in whichof(g, l); d = get!(() -> new(g, :b), bits, node(g, i).imm[2]); out!(g, "CLRB", d); end
    when(g, us) do
        ks = phis!(g, l)
        (m, want) = isempty(vs) ? (0, true) : allbits(g, vs)
        live = new(g, :b); ids = new(g, :ids)
        seq = placeof(g, l)
        at = out!(g, "VLOOP", 0, 0, 0, m, (want ? 1 : 0) | seq << 1, live, ids)
        push_!(g, :masked, l); used = [i for i in needs(g, l) if kindof(g, i) !== :U]
        for k in ks; note!(g, L.phi[k], g.phireg[L.phi[k]]); end
        # Columns from outside that this loop reads: a packed copy goes to a spare one.
        outside = R[]
        for i in used
            r = kindof(g, i) === :A ? find(g, -i) : find(g, i); r === nothing && error("a value from outside the loop is missing: $(node(g, i).op)")
            r in outside || push!(outside, r)
        end
        turn!(g, l, 0; whichbits=bits, captures=caps)
        patch!(g, at, 3, here(g)); latch!(g, l, ks)
        patch!(g, at, 4, here(g))
        for k in ks; f = g.phireg[L.phi[k]]; f.cls === :s || out!(g, f.cls === :b ? "PKB" : "PK", f, 0); end
        for r in outside; spare = new(g, r.cls === :b ? :b : :v); out!(g, r.cls === :b ? "PKB" : "PK", r, spare); push!(g.keep, (r, at), (spare, at)); end
        for r in (live, ids); push!(g.keep, (r, here(g) - 1)); end
        pop_!(g); patch!(g, at, 2, here(g)); push!(g.spans, (at, here(g) - 1, trip(g, l)))
    end
    for (i, d) in caps; before[i] = d; push!(g.keep, (d, here(g))); end
    for i in whichof(g, l); before[i] = bits[node(g, i).imm[2]]; push!(g.keep, (before[i], here(g))); end
end

# ---------------------------------------------------------------- recursion
"""
A recursion: the body of the function runs on a frame, a block of calls in columns of its own. Where the body calls, all calls of the frame that
don't wait for each other's answers go out together.
"""
function rec!(g, l)
    L = loop(g, l); us, vs = split_(g, L.guard); g.mode[end] === :uniform && giveup("a recursion that isn't in the lanes")
    foreach(q -> bit(g, q[1]), vs); ks = livephis(g, l); before = g.scopes[end]; seq = [it.seq for it in items(g, node_parent(g, l)) if it.kind === :loop && it.what == l][1]
    for i in needs(g, l); kindof(g, i) === :U || giveup("a recursion that reads a lane's value from outside"); sreg(g, i); end
    from = [operand(g, L.init[k]) for k in ks]
    dst = Dict(i => new(g, :v) for i in outsof(g, l)); for (_, d) in dst; push!(g.keep, (d, here(g))); end
    when(g, us) do
        (m, want) = isempty(vs) ? (0, true) : allbits(g, vs)
        at = out!(g, "REC", 0, 0, 0, m, want ? 1 : 0, seq, site!(g, (:giveup, "a recursion that is too deep, or fails in several ways"))); out!(g, "RLST", 0, 0)
        ps = [new(g, :v) for _ in ks]; for (p, (r, one)) in zip(ps, from); out!(g, "PARG", p, r, one ? 1 : 0); end
        patch!(g, at, 3, here(g)); push_!(g, :masked, l)
        for (k, p) in zip(ks, ps); note!(g, L.phi[k], p); end
        events = copy(items(g, l)); rest = copy(L.calls); later = Tuple{Int,Int}[]
        function check!(all_)
            for it in copy(events)
                all_ || all(q -> ready(g, q[1]), it.guard) || continue
                a, b = split_(g, it.guard); foreach(q -> bit(g, q[1]), b)
                when(g, a) do; (x, w) = isempty(b) ? (0, true) : allbits(g, b); out!(g, "EVB", x, w ? 1 : 0, 1, what(g, it), it.seq, findfirst(==((it.kind, it.what)), g.sites)); end
                filter!(!=(it), events)
            end
        end
        while !isempty(rest)
            now = [c for c in rest if all(q -> ready(g, q[1]), c[1]) && all(k -> ready(g, c[2][k]), ks)]; isempty(now) && giveup("calls that wait for each other")
            check!(false)
            made = [(isempty(c) ? (0, true) : allbits(g, c), [operand(g, a[k]) for k in ks], j) for (c, a, j) in now]
            top = out!(g, "CALLS", 0); answers = Tuple{Int,R}[]
            for ((x, w), as, j) in made
                q = out!(g, "CALL", 0, x, w ? 1 : 0)
                for (p, (r, one)) in zip(ps, as); out!(g, "PASS", p, r, one ? 1 : 0); end
                for i in sort(collect(g.live)); y = node(g, i); y.op === :callres && y.imm[1] == l && y.imm[2] == j || continue
                    d = new(g, :v); push!(later, (out!(g, "RESV", d, 0, 0, y.imm[3]), y.imm[3])); push!(answers, (i, d)); end
                patch!(g, q, 2, here(g))
            end
            patch!(g, top, 2, here(g)); for (i, d) in answers; note!(g, i, d); end
            filter!(c -> !(c in now), rest)
        end
        check!(true)
        ret = Dict(k => operand(g, L.ret[k]) for k in unique([[k for (_, k) in later]; [findfirst(==(node(g, i).args[1]), L.ret) for i in keys(dst)]]))
        for (q, k) in later; (r, one) = ret[k]; g.code[q][3] = r; g.code[q][4] = one ? 1 : 0; end
        patch!(g, at, 4, here(g)); pop_!(g)
        for (i, d) in dst; (r, one) = ret[findfirst(==(node(g, i).args[1]), L.ret)]; out!(g, "PRET", d, r, one ? 1 : 0); end
        patch!(g, at, 2, here(g)); push!(g.spans, (at, here(g) - 1, 8.0))
    end
    for (i, d) in dst; before[i] = d; push!(g.keep, (d, here(g))); end
end
node_parent(g, l) = g.p.u.loops[l].parent
"The place of an inner loop in its turn."
placeof(g, l) = (u = node_parent(g, l); u == 0 || !haskey(g.p.loops, u) ? 0 : (k = findfirst(it -> it.kind === :loop && it.what == l, loop(g, u).items); k === nothing ? 0 : loop(g, u).items[k].seq))

# ---------------------------------------------------------------- the lanes
function block!(g, l)
    L = loop(g, l); us = L.guard; before = g.scopes[end]
    which = isempty(whichof(g, l)) ? 0 : new(g, :s)
    results = Dict{Int,R}(i => new(g, :s) for i in outsof(g, l))
    for (_, d) in results; push!(g.keep, (d, here(g))); end
    when(g, us) do
        outer!(g, l); ks = livephis(g, l)
        for k in ks; d = new(g, :s); out!(g, "mov", d, sreg(g, L.init[k])); g.phireg[L.phi[k]] = d; end
        caps, edges, ordered = conflicts!(g)
        groups!(g, edges)
        at = out!(g, "BLOCK", 0, 0, 0, which, 0)
        # May the block have to start again? Then its stores are written down, and none goes straight into the array.
        again = !isempty(g.own) || any(m -> isrec(g, m), g.loops_live); g.dirty |= again && any(q -> q.mem, g.groups); g.code[at][6] = (g.dirty ? 1 : 0) + (g.dirty || again ? 2 : 0)
        push_!(g, :block, l)
        for k in ks; f = L.phi[k]; kindof(g, f) === :A && note!(g, f, g.phireg[f]); end
        # What the counter alone decides comes first: how long this block is.
        pre = Dict{Int,Bool}()
        for it in items(g, l)
            it.kind in (:fail, :leave, :giveup) && !(it.seq in g.grouped) || continue
            a, b = split_(g, it.guard); length(b) == 1 && affine(g, b[1]) !== nothing && all(q -> ready(g, q[1]), a) && ready(g, b[1][1]) || continue
            when(() -> eva!(g, it, b[1]), g, a); pre[it.seq] = true
        end
        for c in caps
            if c[1] === :const; out!(g, "CAPN", constreg(g, UInt64(c[2])))
            elseif c[1] === :ahead; d = new(g, :s); (x, y) = c[4] > 0 ? (c[2], c[3]) : (c[3], c[2]); out!(g, "sub", d, sreg(g, x), sreg(g, y)); out!(g, "CAPN", d)
            else out!(g, "CAPU", sreg(g, c[2]), sreg(g, c[3]), sreg(g, c[4])); end
        end
        for a in g.own, it in items(g, l)      # stores and loads of this turn itself
            it.kind === :store && it.what[1] == a || continue
            ready(g, it.what[2]) && kindof(g, it.what[2]) !== :V || giveup("a store whose place is known too late")
            k = it.what[2]; out!(g, "OWN", a, sreg(g, k), kindof(g, k) === :A ? sreg(g, g.step[k]) : constreg(g, UInt64(0)), 1)
        end
        for i in sort(collect(g.live)); x = node(g, i); x.op === :load && x.imm[1] in g.own && x.scope == l && ready(g, x.args[1]) || continue
            k = x.args[1]; out!(g, "OWN", x.imm[1], sreg(g, k), kindof(g, k) === :A ? sreg(g, g.step[k]) : constreg(g, UInt64(0)), 0); end
        pending = turn!(g, l, which; caps=pre)
        # Stores in order that may end the block come before anything that counts on the block's length.
        ends = [q for q in eachindex(g.groups) if any(it -> it.kind !== :store, g.groups[q].items)]
        if !isempty(ends)
            count(q -> q.mem, g.groups) == 1 && length(ends) == 1 || giveup("stores in order at two places, and one of them may end the loop")
            group!(g, ends[1]; now=true)
        end
        g.eventsdone = true
        # Everything that the end needs is made before anything is stored.
        final = Dict{Int,Any}()
        want(v) = begin
            haskey(final, v) && return
            q = get(g.groupof, v, 0)
            if q != 0
                g.groups[q].done || group!(g, q)
                ph = findfirst(k -> L.next[k] == v, ks)
                if g.groups[q].late && ph !== nothing; final[v] = g.phireg[L.phi[ks[ph]]]; return; end
            end
            final[v] = kindof(g, v) in (:U, :A) ? sreg(g, v) : value(g, v)
        end
        direct = Dict{Int,Any}()
        if length(pending) >= 1
            for it in pending     # the last operation may write into the array itself
                a, idx, vs, esz, _ = it.what
                !g.dirty && isempty(it.guard) && !(a in ordered) && length(vs) == 1 && vs[1][3] == 8 && esz == 8 && kindof(g, idx) === :A && sconst(g, g.step[idx]) == 1 && count(x -> x.what[1] == a, pending) == 1 || continue
                v = vs[1][2]; x = node(g, v)
                kindof(g, v) === :V && !haskey(g.groupof, v) && get(g.uses[end], v, 0) == 1 && find(g, v) === nothing && !x.bool && !(x.op in (:load, :phi, :out, :which)) && x.scope == l || continue
                direct[it.seq] = v
            end
        end
        for i in outsof(g, l); want(node(g, i).args[1]); end
        for k in ks; kindof(g, L.phi[k]) === :A || want(L.next[k]); end
        for q in eachindex(g.groups); g.groups[q].done || group!(g, q); end
        rest = [it for it in pending if !haskey(direct, it.seq)]
        for it in pending; haskey(direct, it.seq) && (foreach(a -> prepare(g, a), node(g, direct[it.seq]).args); sreg(g, it.what[2])); end
        for it in rest; foreach(v -> operand(g, v[2]), it.what[3]); value(g, it.what[2]); foreach(q -> value(g, q[1]), it.guard); end
        loadsbefore!(g, versions(pending))
        inorder = [it for it in rest if it.what[1] in ordered]; commit!(g, [it for it in rest if !(it.what[1] in ordered)])
        for it in pending
            haskey(direct, it.seq) || continue
            d = new(g, :p); b = sreg(g, it.what[2]); out!(g, "OUT", d, it.what[1], b, 0, 0, 0, it.seq); col(g, direct[it.seq]; into=d); out!(g, "FLUSH", d, it.what[1], b, 0, 0, 0, it.seq)
        end
        isempty(inorder) || serial!(g, () -> commit!(g, inorder), Set{Int}(), 0)
        # What the way out and the step to the next block need is made before the two part.
        for v in keys(final); kindof(g, v) === :A && final[v].cls === :s && sreg(g, g.step[v]); end
        for k in ks; kindof(g, L.phi[k]) === :A && sreg(g, g.step[L.phi[k]]); end
        patch!(g, at, 3, here(g))
        for (i, d) in results
            v = node(g, i).args[1]; r = final[v]
            r.cls === :s ? (kindof(g, v) === :A ? out!(g, "LASTA", d, r, sreg(g, g.step[v])) : out!(g, "mov", d, r)) : out!(g, r.cls === :b ? "LASTB" : "LASTV", d, r)
        end
        patch!(g, at, 4, here(g))
        # The next block's values, all at once: a value that is itself a variable of the loop is copied before any of them changes.
        regs = Set(g.phireg[L.phi[k]] for k in ks); copies = Tuple{R,R}[]; rests = Int[]
        hand(d, v, r) = r.cls === :s ? (kindof(g, v) === :A ? out!(g, "LASTA", d, r, sreg(g, g.step[v])) : out!(g, "mov", d, r)) : out!(g, r.cls === :b ? "LASTB" : "LASTV", d, r)
        for k in ks
            f = L.phi[k]; s = g.phireg[f]; kindof(g, f) === :A && continue
            r = final[L.next[k]]; r == s && kindof(g, L.next[k]) !== :A && continue
            if r in regs; d = new(g, :s); hand(d, L.next[k], r); push!(copies, (s, d)); else push!(rests, k); end
        end
        for k in rests; hand(g.phireg[L.phi[k]], L.next[k], final[L.next[k]]); end
        for k in ks; f = L.phi[k]; kindof(g, f) === :A && out!(g, "ADVA", g.phireg[f], g.phireg[f], sreg(g, g.step[f])); end
        for (s, d) in copies; out!(g, "mov", s, d); end
        pop_!(g); patch!(g, at, 2, here(g)); push!(g.spans, (at, here(g) - 1, trip(g, l)))
    end
    for (i, d) in results; before[i] = d; push!(g.keep, (d, here(g))); end
    for i in whichof(g, l); k = node(g, i).imm[2]; d = new(g, :s); out!(g, "eq", d, which, constreg(g, UInt64(k))); before[i] = d; end
end
"Makes what a fused operation will read, but not the operation itself."
function prepare(g, i)
    x = node(g, i)
    if kindof(g, i) === :V && find(g, i) === nothing && !haskey(g.groupof, i) && get(g.uses[end], i, 0) == 1 && x.scope == g.cur[end] && !(x.op in (:load, :phi, :out, :which)) && !isempty(x.args)
        foreach(a -> prepare(g, a), x.args)
    else operand_(g, i); end
end
operand_(g, i) = node(g, i).bool ? (kindof(g, i) === :U ? sreg(g, i) : bit(g, i)) : operand(g, i)

const MO = Dict(:fadd => 0, :fsub => 1, :fmul => 2, :fdiv => 3, :fmin => 4, :fmax => 5)
const FOLDS = Set([:fadd, :fsub, :fmul, :hadd, :hsub, :hmul, :add, :sub, :mul, :and, :or, :xor, :fmin, :fmax, :hmin, :hmax])
"Runs a group of operations lane by lane, once in a block."
function group!(g, q; now=false)
    gr = g.groups[q]; gr.done && return
    gr.mem && !g.eventsdone && !now && giveup("a store in order that an inner loop waits for")
    gr.done = true; gr.late = g.eventsdone; L = loop(g, g.B)
    ing(i) = get(g.groupof, i, 0) == q
    outsideuse(i) = any(get(g.users, i, Set())) do u
        u isa Int && return !ing(u)
        u[1] === :next && return !(gr.late && ing(u[2]))
        u[1] === :init && return true
        u[1] === :item && return !any(it -> it.seq == u[2], gr.items)
        true
    end
    # Out of the loop: the value after the last lane is in the number itself if the group ran last.
    afterloop(i) = any(o -> node(g, o).args[1] == i, outsof(g, g.B))
    isnext(i) = any(k -> L.next[k] == i, livephis(g, g.B))
    column(i) = (us = [u for u in get(g.users, i, Set()) if !(u isa Int && node(g, u).op === :out)]; g2 = any(u -> u isa Int ? !ing(u) : u[1] === :item ? !any(it -> it.seq == u[2], gr.items) : u[1] === :next ? !gr.late : u[1] === :init, us); g2 || afterloop(i) && !(gr.late && isnext(i)))
    # The value that another lane had: the column moved on by one
    if !gr.mem && isempty(gr.items) && length(gr.nodes) == 1
        f = gr.phis[1]; nx = L.next[node(g, f).imm[2]]
        if !node(g, f).bool && !haskey(g.groupof, nx); c = col(g, nx); d = new(g, :v); out!(g, "SHFT", d, g.phireg[f], c); gr.late = false; note!(g, f, d); return; end
    end
    # One operation on the running value
    if !gr.mem && isempty(gr.items) && length(gr.phis) == 1 && length(gr.nodes) in (2, 3)
        f = gr.phis[1]; nx = L.next[node(g, f).imm[2]]; x = node(g, nx); s = g.phireg[f]
        fold(y) = node(g, y).op in FOLDS && f in node(g, y).args && count(==(f), node(g, y).args) == 1 && (node(g, y).args[1] == f || !(node(g, y).op in (:sub, :fsub, :hsub))) && !ing(node(g, y).args[node(g, y).args[1] == f ? 2 : 1])
        if length(gr.nodes) == 2 && fold(nx)
            v = x.args[x.args[1] == f ? 2 : 1]; a, b = column(f), column(nx)
            if !a && !b && x.op === :fadd && !L.simd && node(g, v).op in (:fadd, :fsub, :fmul) && kindof(g, v) === :V && !haskey(g.groupof, v) && find(g, v) === nothing && node(g, v).scope == g.cur[end] && length(get(g.users, v, Set())) == 1      # `s += a * b` in one go
                (p, u1), (q, u2) = operand.(Ref(g), node(g, v).args); out!(g, "FOLD", s, p, string(x.op), 0, 0, q, (MO[node(g, v).op] + 1) * 4 + (u1 ? 1 : 0) + (u2 ? 2 : 0)); return
            end
            c = col(g, v)
            free = x.op === :add
            if !(a && b)
                if !a && !b && free; out!(g, "VFOLD", s, c, string(x.op)); return; end
                d = a || b ? new(g, :v) : 0; d == 0 || note!(g, a ? f : nx, d)
                out!(g, "FOLD", s, c, string(x.op), d, b ? 1 : 0); return
            end
        elseif length(gr.nodes) == 3 && x.op === :select && !node(g, nx).bool && !column(f) && !column(nx)
            for (y, z, want) in ((x.args[2], x.args[3], true), (x.args[3], x.args[2], false))
                z == f && ing(y) && fold(y) && !ing(x.args[1]) && !column(y) || continue
                w = node(g, y); v = w.args[w.args[1] == f ? 2 : 1]; c = col(g, v); m = bit(g, x.args[1])
                if !want; d = new(g, :b); out!(g, "BNOT", d, m); m = d; end
                out!(g, "GFOLD", s, c, string(w.op), m); return
            end
        end
    end
    outside(a) = ing(a) ? nothing : kindof(g, a) === :V ? operand_(g, a) : kindof(g, a) === :A ? (sreg(g, a); sreg(g, g.step[a])) : ready(g, a) ? sreg(g, a) : nothing
    for n in gr.nodes; foreach(outside, node(g, n).args); end
    for f in gr.phis; outside(L.next[node(g, f).imm[2]]); end
    for it in gr.items
        foreach(z -> outside(z[1]), it.guard)
        it.kind === :store && foreach(outside, [it.what[2]; [v[2] for v in it.what[3]]])
    end
    cols = Dict{Int,R}(i => new(g, node(g, i).bool ? :b : :v) for i in gr.nodes if column(i))
    for (_, d) in cols; push!(g.keep, (d, here(g))); end
    merge!(g.serialout, cols)
    serial!(g, function ()
        for f in gr.phis
            note!(g, f, g.phireg[f]); haskey(cols, f) && out!(g, cols[f].cls === :b ? "STB" : "STL", cols[f], g.phireg[f])
        end
        for it in sort(gr.items; by=x -> x.seq)
            if it.kind === :store
                # Loads of this lane that come before the store
                for i in gr.nodes; x = node(g, i); x.op === :load && x.imm[1] == it.what[1] && x.imm[4][2] <= it.what[5] && sreg(g, i); end
                commit!(g, [it])
            else
                for i in gr.nodes; haskey(cols, i) && before(g, i, it) && sreg(g, i); end
                foreach(z -> sreg(g, z[1]), it.guard)
                when(g, it.guard) do; out!(g, "SEV", constreg(g, UInt64(1)), 1, isleave(it) ? 0 : 1, what(g, it), it.seq); end
            end
        end
        for i in gr.nodes; haskey(cols, i) && sreg(g, i); end
        latch!(g, g.B, [k for k in livephis(g, g.B) if L.phi[k] in gr.phis])
    end, Set(gr.nodes), q)
    for (i, d) in cols; note!(g, i, d); push!(g.keep, (d, here(g))); end
end
before(g, i, it) = true
function serial!(g, f, nodes, q)
    at = out!(g, "SER", 0); g.base = length(g.scopes); push!(g.scopes, Dict()); push!(g.mode, :serial); push!(g.cur, q); push!(g.uses, Dict{Int,Int}())
    f(); pop_!(g); patch!(g, at, 2, here(g)); push!(g.spans, (at, here(g) - 1, 1.0))
end

# ---------------------------------------------------------------- the whole
"Puts sums next to each other: a sum may wait until the next one, if nothing in between reads it or jumps."
function gather!(g)
    fold(i) = i[1] == "FOLD" && i[5] == 0
    jumps = Set{Int}(); for i in g.code, a in i; a isa Label && push!(jumps, a.at); end
    for p in length(g.code)-1:-1:1
        fold(g.code[p]) || continue
        s, v = g.code[p][2], g.code[p][3]; q = p + 1
        while q <= length(g.code) && !(q in jumps) && !fold(g.code[q]) && g.code[q][1] isa Int && !(s in g.code[q]) && v != g.code[q][2]; q += 1; end
        q <= length(g.code) && !(q in jumps) && q > p + 1 && fold(g.code[q]) && g.code[q][4] == g.code[p][4] || continue
        i = g.code[p]; for k in p:q-2; g.code[k] = g.code[k+1]; end; g.code[q-1] = i
    end
end

"The program with loop `B` as lanes; `B == 0` runs everything one after another."
function generate(p::Prog, names, B; inputs=())
    g = G(p, names, B); foreach(x -> g.inputs[x] = new(g, :s), inputs)
    B == -1 && return g, [sreg(g, o) for o in p.outs]       # no loop: only these numbers
    liveness!(g); usersof!(g)
    B != 0 && !(B in g.loops_live) && giveup("the loop does nothing")
    B != 0 && kinds!(g)
    loop!(g, p.top)
    outs = [sreg(g, o) for o in p.outs]; gather!(g)
    for r in outs; push!(g.keep, (r, here(g))); end
    g, outs
end
"The loops whose turns may become lanes, from the outside in."
function candidates(p::Prog)
    g = G(p, Dict{String,Int}(), 0); liveness!(g); sort([l for l in g.loops_live if !isrec(g, l)])
end
end
