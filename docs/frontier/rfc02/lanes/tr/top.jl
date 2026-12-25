# The loops of a function that no other loop holds: each becomes a unit, with what it needs from the code before it.
include("graph.jl")
module Top
using ..Graph
import ..Graph: Unit, Frame, Val, Sc, Agg, Arr, ARef, Obj, Undef, Poison, Node, ArrInfo, Cube, GiveUp, giveup, push, isnum, analyze, loop!, builtin, lift, statement
const CC = Core.Compiler

"A value from before the loop: `root` is an SSA value or an argument, `path` the fields to follow."
function input(u, root, path, T)
    if isnum(T); return Sc(push(u, Node(:input, Int[], (root, path), T, 0))); end
    if T isa DataType && (T <: Array || T <: Memory) && isconcretetype(T)
        E = eltype(T)
        isbitstype(E) || return Poison("an array of $E")
        k = get!(u.arrof, (root, path)) do
            push!(u.arrs, ArrInfo(E, T <: Array ? ndims(T) : 1, nothing, string(root, path))); length(u.arrs)
        end
        return Arr(k)
    end
    if T isa DataType && isdefined(T, :instance); return Obj(T.instance); end
    if T isa DataType && isconcretetype(T) && !ismutabletype(T) && fieldcount(T) > 0
        return Agg(T, Val[input(u, root, (path..., i), fieldtype(T, i)) for i in 1:fieldcount(T)])
    end
    Poison("a value of type $T from before the loop")
end

const PURE = union(Graph.PLAIN, Graph.COMPARE, Graph.CONVERT, Set([:not_int, :bitcast]))
struct Piece; unit::Unit; head::Int; loop::Int; exits::Any; frame::Frame; phis::Vector{Int}; why::String; end

function headinit(u, fr, ci, body, i)
    p = ci.code[i]
    vs = Any[p.values[k] for k in eachindex(p.edges) if isassigned(p.values, k) && !(Graph.blockof(fr.code, Int(p.edges[k])) in body)]
    if length(unique(vs)) == 1 && !(vs[1] isa Core.SSAValue && length(vs) < count(e -> !(Graph.blockof(fr.code, Int(e)) in body), p.edges)); return Graph.arg(u, fr, vs[1]); end
    input(u, Core.SSAValue(i), (), CC.widenconst(ci.ssavaluetypes[i]))
end

"One piece for each outermost loop of `f`'s typed code."
function pieces(ci, sp=())
    code = analyze(ci); out = Piece[]
    for h in sort([h for (h, g) in code.up if g == 0])
        u = Unit(); body = Set(code.heads[h])
        fr = Ref{Any}()
        function live(a)
            if a isa Core.SSAValue
                st = ci.code[a.id]; T = CC.widenconst(ci.ssavaluetypes[a.id])
                Graph.blockof(code, a.id) in body && return Undef()
                # Look through simple code before the loop, so that a size is known to be a size.
                if st isa Expr && st.head === :call
                    f = Graph.resolve(st.args[1])
                    ok = f isa Core.IntrinsicFunction ? Symbol(nameof(f)) in PURE : f === Core.getfield || f === Core.tuple
                    if ok
                        v = try; statement(u, fr[], st, T, Cube()); catch e; e isa GiveUp || rethrow(); nothing; end
                        v === nothing || v isa Poison || return v
                    end
                elseif st isa Core.PhiNode     # one way in, or the same on all
                    vs = unique(Any[st.values[k] for k in eachindex(st.values) if isassigned(st.values, k)])
                    whole = length(st.values) == length(code.blocks[Graph.blockof(code, a.id)].preds) && all(k -> isassigned(st.values, k), eachindex(st.values))
                    length(vs) == 1 && (whole || !(vs[1] isa Core.SSAValue)) && return Graph.arg(u, fr[], vs[1])
                elseif st isa Core.PiNode || st isa Expr && st.head === :new && T isa DataType && !ismutabletype(T)
                    v = try; statement(u, fr[], st, T, Cube()); catch e; e isa GiveUp || rethrow(); nothing; end
                    v === nothing || return v
                end
                return input(u, a, (), T)
            end
            n = a isa Core.Argument ? a.n : a.id
            T = ci.slottypes[n]
            T isa Core.Const && return lift(u, T.val)
            input(u, Core.Argument(n), (), CC.widenconst(T))
        end
        fr[] = Frame(code, Vector{Val}(undef, length(ci.slottypes)), Any[nothing for _ in ci.code], sp, Dict(), Dict(), live)
        phis = Int[i for i in code.blocks[h].stmts if ci.code[i] isa Core.PhiNode]
        try
            inits = Val[headinit(u, fr[], ci, body, i) for i in phis]
            exits = loop!(u, fr[], h, nothing, Cube(); inits)
            why = surely(u, u.items[end])
            why === nothing || giveup(why)
            push!(out, Piece(u, h, u.items[end][end].what, exits, fr[], phis, ""))
        catch e
            e isa GiveUp || rethrow()
            push!(out, Piece(u, h, 0, nothing, fr[], phis, e.why))
        end
    end
    out
end

"The reason of a `giveup` that every turn reaches."
function surely(u, items)
    for it in items
        isempty(it.guard) || continue
        it.kind === :giveup && return it.what
        if it.kind === :loop; w = surely(u, u.loops[it.what].items); w === nothing || return w; end
    end
    nothing
end

function show_unit(io, u::Unit, items=u.items[1], ind="")
    nm(i) = (n = u.nodes[i]; n.op === :const ? string(n.imm) : "%$i")
    g(c) = isempty(c) ? "" : " if " * join([(p ? "" : "!") * "%$i" for (i, p) in c], "&")
    used = Set{Int}()
    function use(i); i in used && return; push!(used, i); n = u.nodes[i]; foreach(use, n.args); if n.op === :phi; L = u.loops[n.imm[1]]; use(L.init[n.imm[2]]); use(L.next[n.imm[2]]); end; end
    function visit(its); for it in its; for l in it.guard; use(l[1]); end
        it.kind === :store && (use(it.what[2]); foreach(p -> use(p[2]), it.what[3])); it.kind === :loop && (L = u.loops[it.what]; foreach(use, L.init); foreach(use, L.next); visit(L.items)); end; end
    visit(items)
    for i in sort(collect(used)); n = u.nodes[i]; n.op === :const && continue
        println(io, "  %$i@$(n.scope) = $(n.op)$(n.imm === nothing ? "" : n.imm)(", join(nm.(n.args), ", "), ")::", n.ty); end
    function items_(its, ind)
        for it in its
            if it.kind === :loop; L = u.loops[it.what]
                println(io, ind, "loop $(L.id)", g(it.guard), " writes $(collect(L.writes))"); for k in eachindex(L.phi); println(io, ind, "  phi %$(L.phi[k]) = ", nm(L.init[k]), " then ", nm(L.next[k])); end
                items_(L.items, ind * "  ")
            elseif it.kind === :store; println(io, ind, "store a$(it.what[1])[", nm(it.what[2]), "] = ", join([nm(p[2]) for p in it.what[3]], ","), g(it.guard))
            else println(io, ind, it.kind, " ", it.what, g(it.guard)); end
        end
    end
    items_(items, ind)
end
end
