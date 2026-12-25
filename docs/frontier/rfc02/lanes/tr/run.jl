# Puts a program in the place of its loop, in Julia's own typed code, and runs it.
include("top.jl"); include("lower.jl"); include("gen.jl"); include("encode.jl")
module Run
using ..Graph, ..Top, ..Lower, ..Gen, ..Encode
import ..Graph: Sc, Agg, Arr, ARef, Obj, Poison, Undef, GiveUp, giveup, uty
const CC = Core.Compiler
const LIB = get(ENV, "LANES_LIB", joinpath(@__DIR__, "../engine/liblanes." * (Sys.isapple() ? "dylib" : "so")))
const NAMES = Ref{Dict{String,Int}}()
function names()
    isassigned(NAMES) && return NAMES[]
    b = zeros(UInt8, 1 << 16); n = @ccall LIB.lanes_names(b::Ptr{UInt8}, length(b)::Csize_t)::Csize_t
    NAMES[] = Dict(String(split(l)[1]) => parse(Int, split(l)[2]) for l in split(String(b[1:n]), '\n') if !isempty(l))
end

struct Failed <: Exception; kind::String; end
struct GaveUp <: Exception; why::String; end

"What the engine needs to run one loop: `I` says how many numbers and arrays, `O` the types that come back."
mutable struct Loop{NI,NA,D,O}
    m::Ptr{Cvoid}; first::Int; ins::Vector{UInt64}; arrs::Vector{UInt}; outs::Vector{UInt64}; regs::Vector{UInt32}; sites::Vector{Any}; written::Vector{Bool}
    piece::Any; prog::Any; lanes::Int
    # Conditions that the loop asks but doesn't change are found out first, and each set of answers has its own program, made when first met.
    dec::Any; key::UInt64; table::Dict{UInt64,Any}; special::Any
end
@inline raw(x::Bool) = UInt64(x)
@inline raw(x::T) where T = UInt64(reinterpret(uty(T), x))
@inline cooked(::Type{Bool}, x) = x != 0
@inline cooked(::Type{T}, x) where T = reinterpret(T, x % uty(T))
"Arguments: first the numbers, then the arrays. `D` lists the sizes that count as numbers: (array, dimension)."
@generated function go(l::Loop{NI,NA,D,O}, xs::Tuple) where {NI,NA,D,O}
    b = Expr(:block)
    push!(b.args, :(ins = l.ins; arrs = l.arrs; outs = l.outs))
    for k in 1:NI; push!(b.args, :(@inbounds ins[$k] = raw(xs[$k]))); end
    for (k, (a, d)) in enumerate(D); push!(b.args, :(@inbounds ins[$(NI + k)] = $(fieldtype(xs, NI + a) <: Array ? :(size(xs[$(NI + a)], $d)) : :(length(xs[$(NI + a)]))) % UInt64)); end
    for k in 1:NA; push!(b.args, :(@inbounds arrs[$(2k + 1)] = UInt(pointer(xs[$(NI + k)])); @inbounds arrs[$(2k + 2)] = length(xs[$(NI + k)]) % UInt)); end
    # A written array that shares memory with another: the order of loads and stores was found as if they were apart. And places in an array are
    # counted from the start of its memory, which isn't where it starts after `popfirst!`.
    for k in 1:NA
        A = fieldtype(xs, NI + k); x = :(xs[$(NI + k)])
        A <: Array && push!(b.args, :(pointer($x) == pointer($x.ref.mem) || shifted()))
        for j in 1:NA; j == k && continue
            push!(b.args, :(@inbounds l.written[$k] && $(j < k ? :(!l.written[$j]) : true) && arrs[$(2k + 1)] < arrs[$(2j + 1)] + arrs[$(2j + 2)] * $(Base.elsize(fieldtype(xs, NI + j))) &&
                arrs[$(2j + 1)] < arrs[$(2k + 1)] + arrs[$(2k + 2)] * $(Base.elsize(A)) && shared()))
        end
    end
    push!(b.args, :(l.dec === nothing || decide!(l, $(NI + length(D)))))
    call = :(@ccall LIB.lanes_run(l.m::Ptr{Cvoid}, ins::Ptr{UInt64}, l.first::Csize_t, $(NI + length(D))::Csize_t, arrs::Ptr{UInt}, outs::Ptr{UInt64}, l.regs::Ptr{UInt32}, $(fieldcount(O))::Csize_t)::Int64)
    push!(b.args, :(st = GC.@preserve xs $call), :(st == 0 || failed(l, st)))
    push!(b.args, Expr(:tuple, [:(@inbounds cooked($(T), outs[$k])) for (k, T) in enumerate(fieldtypes(O))]...))
    b
end
for n in 0:48      # one method for each number of arguments, so that each is compiled for its own types
    xs = [Symbol(:x, k) for k in 1:n]; @eval (l::Loop)($(xs...)) = go(l, ($(xs...),))
end
@noinline shared() = throw(GaveUp("a written array shares its memory with another"))
@noinline shifted() = throw(GaveUp("an array that doesn't start where its memory does"))
@noinline function failed(l, st); (k, w) = l.sites[st]; k === :fail ? throw(Failed(w)) : throw(GaveUp(w)); end

struct Machine; m::Ptr{Cvoid}; first::Int; regs::Vector{UInt32}; sites::Vector{Any}; prog::Any; lanes::Int; outs::Vector{UInt64}; end
function decide!(l, ni)
    d = l.dec::Machine; ins = l.ins; arrs = l.arrs; outs = d.outs; regs = d.regs
    GC.@preserve ins arrs outs regs @ccall LIB.lanes_run(d.m::Ptr{Cvoid}, ins::Ptr{UInt64}, d.first::Csize_t, ni::Csize_t, arrs::Ptr{UInt}, outs::Ptr{UInt64}, regs::Ptr{UInt32}, length(outs)::Csize_t)::Int64
    key = UInt64(0); for k in eachindex(outs); @inbounds key |= (outs[k] & 1) << (k - 1); end
    key == l.key || switch!(l, key)
    nothing
end
@noinline function switch!(l, key)
    x = get!(l.table, key) do; length(l.table) > 8 ? l.table[typemax(UInt64)] : Base.invokelatest(l.special, key); end
    l.key = key; l.m = x.m; l.first = x.first; l.regs = x.regs; l.sites = x.sites; l.prog = x.prog; l.lanes = x.lanes
end

"The best program for a piece: every loop of the nest is tried as the one whose turns become lanes."
function best(piece, outs; only=nothing, force=nothing, assume=(), inputs=())
    u = piece.unit; p = Lower.program(u, piece.loop, outs, assume); all_ = Any[]; whys = String[]
    for B in [Gen.candidates(p); 0]
        force === nothing || B == force || continue
        only === :order && B != 0 && continue
        try
            g, rs = Gen.generate(p, names(), B; inputs); push!(all_, (B, Encode.encode(g, rs, names())))
        catch e
            e isa GiveUp || haskey(ENV, "RETHROW") && rethrow(); push!(whys, "loop $B: $(e isa GiveUp ? e.why : "THE TRANSLATOR BROKE: $(first(sprint(showerror, e), 60))")")
        end
    end
    isempty(all_) && giveup(join(whys, "; "))
    blocks = [x for x in all_ if x[1] != 0]
    pick = only === :blocks && !isempty(blocks) ? blocks : all_
    (B, prog) = pick[argmin([x[2].cost for x in pick])]
    B, prog, all_, whys
end

mutable struct Result; f::Any; loops::Vector{Any}; whys::Vector{Any}; end

"`f` with its loops given to the engine. What isn't taken stays Julia's, with the reason."
function translate(f, types; only=nothing, force=nothing, pick=(k -> true))
    ci, rt = code_typed(f, types)[1]; mi = Base.method_instance(f, types); sp = mi.sparam_vals
    any(st -> st isa Core.EnterNode, ci.code) && return Result(f, Any[nothing], Any["a function with `try`"])
    ps = try Top.pieces(ci, sp) catch e; haskey(ENV, "RETHROW") && rethrow(); return Result(f, Any[nothing], Any["THE TRANSLATOR BROKE: $(first(sprint(showerror, e), 80))"]); end; done = Any[]; whys = Any[]
    for (k, p) in enumerate(ps)
        if p.why != ""; push!(whys, p.why); push!(done, nothing); continue; end
        try
            pick(k) || giveup("left out"); push!(done, make(ci, p, only, force)); push!(whys, "")
        catch e; e isa GiveUp || haskey(ENV, "RETHROW") && rethrow(); push!(whys, e isa GiveUp ? e.why : "THE TRANSLATOR BROKE: $(first(sprint(showerror, e), 80))"); push!(done, nothing); end
    end
    all(isnothing, done) && return Result(f, done, whys)
    Result(rebuild(ci, rt, types, ps, done), done, whys)
end

struct Made; loop::Any; args::Vector{Any}; values::Dict{Int,Any}; whichs::Vector{Int}; exits::Any; types::Vector{Any}; B::Int; prog::Any; all::Any; whys::Any; end
function make(ci, p, only, force)
    u = p.unit; code = p.frame.code; body = Set(code.heads[p.head])
    inbody(i) = Graph.blockof(code, i) in body
    # Which values does the code after the loop use?
    used = Int[]; scan(x) = x isa Core.SSAValue && inbody(x.id) && push!(used, x.id)
    for (i, st) in enumerate(ci.code)
        inbody(i) && continue
        if st isa Core.PhiNode; for k in eachindex(st.values); isassigned(st.values, k) && scan(st.values[k]); end
        else foreach(scan, operands(st)); end
    end
    outs = Int[]; types = Any[]; values = Dict{Int,Any}()
    function take(v::Sc); push!(outs, v.id); push!(types, u.nodes[v.id].ty); (:num, length(outs)); end
    take(v::Agg) = (:agg, v.T, [take(x) for x in v.parts])
    take(v::Obj) = (:obj, v.x)
    take(v::Undef) = (:obj, nothing)
    take(v::Arr) = (:arr, v.id)
    take(v::Poison) = giveup(v.why)
    take(v) = giveup("a place in an array, used after the loop")
    for i in unique(used); values[i] = take(Graph.arg(u, p.frame, Core.SSAValue(i))); end
    whichs = Int[]
    for (_, _, _, w) in p.exits; if w != 0; push!(outs, w); push!(types, Bool); push!(whichs, length(outs)); end; end
    B, prog, all_, whys = best(p, outs; only, force)
    # Numbers first, then sizes; both are inputs of the program in its own order.
    nums = Any[]; dims = Any[]; order = Int[]
    for (k, x) in enumerate(prog.inputs); x[1] === :dim ? push!(dims, k) : push!(nums, k); end
    args = Any[prog.inputs[k][2] for k in nums]; arrs = Any[]; where_ = Dict{Int,Int}()
    for (k, a) in enumerate(u.arrs); if a.val === nothing; push!(arrs, k); where_[k] = length(arrs); end; end
    back = Dict(v => k for (k, v) in u.arrof)
    for k in arrs; push!(args, back[k]); end
    D = Tuple([(where_[prog.inputs[k][2][1]], prog.inputs[k][2][2]) for k in dims])
    # The program's inputs are renumbered: numbers, then sizes. Arrays: those from outside, then the constant tables.
    perm = [nums; dims]; place = Dict(k => j for (j, k) in enumerate(perm))
    tables = [k for (k, a) in enumerate(u.arrs) if a.val !== nothing]; na = length(u.arrs) + 1
    amap = Dict{Int,Int}(); for (j, k) in enumerate([arrs; tables]); amap[k] = j; end
    function machine(prog, B)
        ncode = reshape(copy(prog.code), 8, :); renumber!(ncode, prog, place); remap!(ncode, amap); consts = prog.consts
        m = GC.@preserve ncode consts @ccall LIB.lanes_new(ncode::Ptr{UInt32}, prog.ncode::Csize_t, prog.ns::Csize_t, prog.nb::Csize_t, prog.nv::Csize_t, consts::Ptr{UInt64}, length(consts)::Csize_t, na::Csize_t)::Ptr{Cvoid}
        lo = prog.first; outr = UInt32[lo <= r < lo + length(prog.inputs) ? lo + place[r-lo+1] - 1 : r for r in prog.outs]      # an input may be a result
        Machine(m, prog.first, [outr; UInt32(0)], prog.sites, prog, B, zeros(UInt64, length(prog.outs)))
    end
    av = zeros(UInt, 2na); hold = Any[]
    for k in tables; t = u.arrs[k].val; t isa Tuple && (t = collect(t)); push!(hold, t); av[2amap[k]+1] = UInt(pointer(t)); av[2amap[k]+2] = length(t); end
    push!(TABLES, hold)
    whole = machine(prog, B); dec, conds = decision(u, p.loop, prog.inputs, machine)
    special(key) = try
        b, q, _, _ = best(p, outs; only, force, assume=[(c, key >> (k - 1) & 1 == 1) for (k, c) in enumerate(conds)], inputs=prog.inputs)
        length(q.inputs) == length(prog.inputs) ? machine(q, b) : whole
    catch e; e isa GiveUp || rethrow(); whole; end
    L = Loop{length(nums),length(arrs),D,Tuple{types...}}(whole.m, whole.first, zeros(UInt64, max(1, length(perm))), av, zeros(UInt64, max(1, length(outs))), whole.regs, whole.sites, Bool[k in u.loops[p.loop].writes for k in arrs], p, prog, B,
        dec, typemax(UInt64), Dict{UInt64,Any}(typemax(UInt64) => whole), special)
    push!(TABLES, L); OUTS[L] = outs          # compiled code names it, and nothing else holds it
    Made(L, args, values, whichs, p.exits, types, B, prog, all_, whys)
end
"A small program that answers the loop's fixed conditions, as far as they follow from the loop's own inputs."
function decision(u, loop, inputs, machine)
    p = Lower.Prog(u, Lower.P[], Dict{Lower.P,Int}(), Dict{Int,Int}(), Dict{Int,Lower.PLoop}(), loop, Int[]); have = Set(inputs)
    known = Dict{Int,Bool}()
    needs(i) = get!(() -> (x = p.n[i]; x.op in (:input, :dim) ? (x.op, x.imm) in have : x.op in (:phi, :out, :which) ? false : all(needs, x.args)), known, i)
    conds = [c for c in Lower.fixed(u, loop) if needs(Lower.lower(p, c))]
    isempty(conds) && return nothing, conds
    conds = conds[1:min(end, 60)]; p.outs = [Lower.lower(p, c) for c in conds]
    g, rs = Gen.generate(p, names(), -1; inputs)
    machine(Encode.encode(g, rs, names()), 0), conds
end
const TABLES = Any[]
const OUTS = IdDict{Any,Vector{Int}}()      # for `gpu/`: what the code after a loop needs
"Inputs sit in the numbers after the constants; which register is which argument is ours to choose."
function renumber!(code, prog, place)
    lo = prog.first; hi = lo + length(prog.inputs) - 1; kinds = shape()
    for c in eachcol(code), k in 2:8
        isreg(kinds, c, k) && lo <= c[k] <= hi && (c[k] = lo + place[c[k]-lo+1] - 1)
    end
end
function remap!(code, amap)
    byname = names(); second = Set(byname[x] for x in ("LDC", "LDG", "LDS", "STC", "STG", "STS", "SSTS", "OUT", "FLUSH")); own = byname["OWN"]
    for c in eachcol(code); c[1] in second && (c[3] = amap[c[3]]); c[1] == own && (c[2] = amap[c[2]]); end
end
# Which words of an instruction are registers
const REGS = Dict("UIF" => (2,), "BLOCK" => (5,), "LEAVES" => (2, 5), "CAPN" => (2,), "CAPU" => (2, 3, 4), "EVB" => (2,), "EVA" => (3, 4, 5), "VLOOP" => (5, 7, 8), "LVB" => (2,), "CAPV" => (2, 3), "CAPS" => (2, 3), "CAPB" => (2, 3), "CAPK" => (2, 3), "PK" => (2, 3), "PKB" => (2, 3),
    "LASTV" => (2, 3), "LASTB" => (2, 3), "LASTA" => (2, 3, 4), "ADVA" => (2, 3, 4), "SWAP" => (2, 3), "CLRB" => (2,), "IDX" => (2, 3, 4), "LDL" => (2, 3), "LDB" => (2, 3), "STL" => (2, 3), "STB" => (2, 3), "SEV" => (2,), "LNA" => (2, 3, 4), "ARM" => (3, 6), "REC" => (5,), "RLST" => (), "PARG" => (2, 3), "CALLS" => (), "CALL" => (3,), "PASS" => (2, 3), "RESV" => (2, 3), "PRET" => (2, 3), "RL" => (), "HALT" => (), "SCAT" => (2, 3, 4), "SHFT" => (2, 3, 4),
    "LDC" => (2, 4, 5), "LDG" => (2, 4), "LDS" => (2, 4), "STC" => (2, 4, 5), "STG" => (2, 4), "STS" => (2, 4), "SSTS" => (2, 4), "OUT" => (2, 4), "FLUSH" => (2, 4), "OWN" => (3, 4), "BAND" => (2, 3, 4), "BOR" => (2, 3, 4), "BXOR" => (2, 3, 4), "BNOT" => (2, 3), "BANDN" => (2, 3, 4),
    "BFILL" => (2, 3), "NOP" => (2,), "FOLD" => (2, 3, 5, 7), "GFOLD" => (2, 3, 5), "VFOLD" => (2, 3), "SER" => (), "ULOOP" => (), "FAILS" => ())
shape() = Dict(names()[k] => v for (k, v) in REGS)
isreg(kinds, c, k) = haskey(kinds, c[1]) ? k in kinds[c[1]] : true

operands(st) = st isa Expr ? st.args : st isa Core.GotoIfNot ? Any[st.cond] : st isa Core.ReturnNode ? (isdefined(st, :val) ? Any[st.val] : Any[]) : st isa Core.PiNode ? Any[st.val] : Any[]

struct New; id::Int; end          # a statement of the new code; an SSAValue is one of the old
"The typed code with each made loop replaced by a call and jumps to where the loop left."
function rebuild(ci, rt, types, ps, done)
    code = ps[1].frame.code; blocks = code.blocks
    new = Any[]; nty = Any[]; owner = Int[]; fresh = Bool[]; at = Dict{Int,Int}(); b_ = Ref(0)
    emit(x, T; f=true) = (push!(new, x); push!(nty, T); push!(owner, b_[]); push!(fresh, f); New(length(new)))
    start = Dict{Int,Int}(); stub = Dict{Tuple{Int,Int},Int}(); vals = Dict{Int,Any}()
    skip = Set{Int}(); heads = Dict{Int,Any}()
    for (p, d) in zip(ps, done); d === nothing && continue; union!(skip, code.heads[p.head]); heads[p.head] = (p, d); end
    for b in eachindex(blocks)
        b_[] = b
        if haskey(heads, b)
            p, d = heads[b]; start[b] = length(new) + 1; body = Set(code.heads[b])
            for i in blocks[b].stmts
                st = ci.code[i]; st isa Core.PhiNode || continue
                ed = Int32[]; vs = Any[]
                for k in eachindex(st.edges); Graph.blockof(code, Int(st.edges[k])) in body && continue; push!(ed, st.edges[k]); isassigned(st.values, k) ? push!(vs, st.values[k]) : resize!(vs, length(vs) + 1); end
                at[i] = length(new) + 1; emit(Core.PhiNode(ed, vs), ci.ssavaluetypes[i]; f=false)
            end
            function reach(root, path)
                root isa Graph.Same && return QuoteNode(root.x), typeof(root.x)      # a global array
                x = root; T = CC.widenconst(root isa Core.SSAValue ? ci.ssavaluetypes[root.id] : ci.slottypes[root.n])
                for f in path; T = fieldtype(T, f); x = emit(Expr(:call, GlobalRef(Core, :getfield), x, f), T); end
                x, T
            end
            xs = Any[reach(a...) for a in d.args]; ats = Tuple(x[2] for x in xs)
            mi = Base.method_instance(d.loop, ats); precompile(d.loop, ats); isdefined(mi, :cache) && (mi = mi.cache)   # its compiled code: a direct call
            r = emit(Expr(:invoke, mi, QuoteNode(d.loop), first.(xs)...), Tuple{d.types...})
            gets = Dict{Int,Any}(); get_(k) = get!(() -> emit(Expr(:call, GlobalRef(Core, :getfield), r, k), d.types[k]), gets, k)
            val(v) = v[1] === :num ? get_(v[2]) : v[1] === :obj ? QuoteNode(v[2]) : v[1] === :arr ? reach([k for (k, n) in p.unit.arrof if n == v[2]][1]...)[1] : emit(Expr(:new, v[2], Any[val(x) for x in v[3]]...), v[2])
            for (i, v) in d.values; vals[i] = val(v); end
            conds = [get_(k) for k in d.whichs]
            for (j, (a, t, _, _)) in enumerate(d.exits)
                j < length(d.exits) && (g = emit(nothing, Any))
                stub[(a, t)] = length(new) + 1; emit(Core.GotoNode(-t), Any)
                j < length(d.exits) && (new[g.id] = Core.GotoIfNot(conds[j], length(new) + 1))
            end
        elseif !(b in skip)
            start[b] = length(new) + 1
            for i in blocks[b].stmts; at[i] = length(new) + 1; emit(ci.code[i], ci.ssavaluetypes[i]; f=false); end
        end
    end
    fix(x) = x isa New ? Core.SSAValue(x.id) : x isa Core.SSAValue ? (haskey(vals, x.id) ? fix(vals[x.id]) : Core.SSAValue(at[x.id])) : x
    for k in eachindex(new)
        st = new[k]
        if st isa Core.PhiNode
            ed = Int32[]; vs = Any[]
            for q in eachindex(st.edges)
                a = Graph.blockof(code, Int(st.edges[q])); e = get(stub, (a, owner[k]), 0)
                e == 0 && !(a in skip) && (e = get(at, Int(st.edges[q]), 0)); e == 0 && continue
                push!(ed, e); isassigned(st.values, q) ? push!(vs, fix(st.values[q])) : resize!(vs, length(vs) + 1)
            end
            new[k] = Core.PhiNode(ed, vs)
        elseif st isa Core.GotoNode; new[k] = Core.GotoNode(start[st.label < 0 ? -st.label : Graph.blockof(code, st.label)])
        elseif st isa Core.GotoIfNot; new[k] = Core.GotoIfNot(fix(st.cond), fresh[k] ? st.dest : start[Graph.blockof(code, st.dest)])
        elseif st isa Core.ReturnNode; isdefined(st, :val) && (new[k] = Core.ReturnNode(fix(st.val)))
        elseif st isa Core.PiNode; new[k] = Core.PiNode(fix(st.val), st.typ)
        elseif st isa Expr; new[k] = Expr(st.head, Any[fix(x) for x in st.args]...)
        end
    end
    c2 = copy(ci); c2.code = new; c2.ssavaluetypes = nty; c2.ssaflags = zeros(UInt32, length(new)); c2.debuginfo = Core.DebugInfo(:none)
    argt = Any[CC.widenconst(t) for t in ci.slottypes]; argt[1] = Tuple{}
    ir = CC.inflate_ir(c2, argt)
    CC.verify_ir(ir)
    Call(Core.OpaqueClosure(ir))
end
"Calls the closure without its type being known: rc1 crashes in some direct calls of a closure made from code."
struct Call; f::Any; end
(c::Call)(args...) = c.f(args...)
end
