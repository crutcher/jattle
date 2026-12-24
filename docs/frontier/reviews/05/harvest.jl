# RFC 05 review: run one of Julia 1.14.0-rc1's own test files with every `<:`-style query recorded, then
# compare model.jl with this Julia on each distinct recorded pair, environments included (measure.jl). The
# file is read from the Julia checkout at the tag (set JULIA_SRC to another checkout).
#   julia +1.14.0-rc1 --startup-file=no harvest.jl [subtype | specificity | core] [shard/nshards] [ablate]
# `subtype` records what the file asks with `<:` and its helpers. The other two also record `isa` and
# `args_morespecific` (both ways), and what their definitions and calls ask: each method that the file
# defines against its siblings, and each compiled call against them.
include(joinpath(@__DIR__, "measure.jl"))
using Serialization
const FILE = isempty(ARGS) || !(ARGS[1] in ("subtype", "specificity", "core")) ? "subtype" : ARGS[1]
const SHARD = (i = findfirst(contains('/'), ARGS); i === nothing ? (1, 1) : Tuple(parse.(Int, split(ARGS[i], '/'))))
source(f) = read(`git -C $(get(ENV, "JULIA_SRC", "../julia")) show v1.14.0-rc1:test/$f`, String)
const RECORDED = Vector{Tuple{Any,Any}}(); const SEEN = Set{Tuple{UInt,UInt}}(); const ERRS = String[]
module Sandbox
    const RECF = Ref{Any}()
    REC(f, a, b) = RECF[](f, a, b)
end
Sandbox.RECF[] = function (f, a, b)
    if (a isa Type || a isa TypeVar) && (b isa Type || b isa TypeVar) && length(RECORDED) < 400_000
        k = (objectid(a), objectid(b))
        k in SEEN || (push!(SEEN, k); push!(RECORDED, (a, b)))
    end
    f === :args_morespecific && return (a <: b; b <: a; Sandbox.RECF[](:<:, b, a); ccall(:jl_type_morespecific, Cint, (Any, Any), a, b) != 0)
    f === :issub || f === :<: ? a <: b : f === :>: ? a >: b : f === :issub_strict ? (a <: b && !(b <: a)) :
    f === :isequal_type ? (a <: b && b <: a) : f === :notequal_type ? !(a <: b && b <: a) : error()
end
const QFUNS = (:issub, :issub_strict, :isequal_type, :notequal_type, :<:, :>:, (FILE == "subtype" ? () : (:args_morespecific,))...)
Core.eval(Sandbox, quote
    ISA(x, T) = (T isa Type && REC(:<:, x isa Type ? Core.TypeEgal{x} : typeof(x), T); isa(x, T))
    INC(f) = foreach(a -> Core.eval($Sandbox, a), Meta.parseall($source(f)).args)
end)
function rw(e, decl = false)
    e isa Expr || return e
    h = e.head
    if !decl && h === :call && length(e.args) == 3 && e.args[1] in QFUNS
        return Expr(:call, GlobalRef(Sandbox, :REC), QuoteNode(e.args[1]), rw(e.args[2]), rw(e.args[3]))
    end
    if !decl && FILE != "subtype" && h === :call && length(e.args) == 3 && e.args[1] === :isa
        return Expr(:call, GlobalRef(Sandbox, :ISA), rw(e.args[2]), rw(e.args[3]))
    end
    h === :call && e.args[1] === :include && return Expr(:call, GlobalRef(Sandbox, :INC), e.args[2])
    if !decl && (h === :<: || h === :>:) && length(e.args) == 2
        return Expr(:call, GlobalRef(Sandbox, :REC), QuoteNode(h), rw(e.args[1]), rw(e.args[2]))
    end
    if (h === :(=) || h === :function) && e.args[1] isa Expr && e.args[1].head in (:call, :where)
        return Expr(h, e.args[1], (rw(a) for a in e.args[2:end])...)
    end
    if h === :macrocall && e.args[1] in (Symbol("@test"), Symbol("@test_broken")) && length(e.args) >= 3
        return Expr(:try, Expr(:block, rw(e.args[3])), false, Expr(:block, nothing))
    end
    if h === :macrocall && e.args[1] === Symbol("@UnionAll") && length(e.args) == 4
        return Expr(:macrocall, e.args[1], e.args[2], rw(e.args[3], true), rw(e.args[4]))
    end
    if h === :where
        return Expr(:where, rw(e.args[1]), (rw(a, true) for a in e.args[2:end])...)
    elseif h === :curly
        return Expr(:curly, (rw(a, true) for a in e.args)...)
    elseif h in (:struct, :abstract, :primitive)
        return e
    end
    Expr(h, (rw(a, decl && h in (:braces, :<:, :>:, :comparison)) for a in e.args)...)
end
ex = rw(Meta.parseall(source(FILE * ".jl")))
redirect_stdout(devnull) do
    redirect_stderr(devnull) do
        for a in ex.args
            try Core.eval(Sandbox, a) catch err; push!(ERRS, sprint(showerror, err)[1:min(end,200)]) end
        end
        for n in names(Sandbox; all = true)
            s = string(n)
            if startswith(s, "test_") && isdefined(Sandbox, n)
                f = getfield(Sandbox, n)
                f isa Function && try Base.invokelatest(f) catch err; push!(ERRS, s * ": " * sprint(showerror, err)[1:min(end,200)]) end
            end
        end
    end
end
# dedupe by identity-insensitive string + object
seen = Dict{String,Tuple{Any,Any}}()
for (a, b) in RECORDED
    k = string(a, " <: ", b, " | ", objectid(a), objectid(b))
    haskey(seen, k) || (seen[k] = (a, b))
end
if FILE != "subtype"      # what the file's definitions and calls ask
    inside(m) = (while m !== parentmodule(m) && m !== Sandbox; m = parentmodule(m); end; m === Sandbox)
    byname = Dict{Any,Vector{Method}}()
    Base.visit(Core.methodtable) do m
        m isa Method && inside(m.module) && push!(get!(byname, (m.module, m.name), Method[]), m)
    end
    for ms in values(byname), a in ms, b in ms
        a === b || (seen[string("sig ", objectid(a.sig), objectid(b.sig))] = (a.sig, b.sig))
        s = a.specializations
        for mi in (s isa Core.MethodInstance ? (s,) : s)
            mi isa Core.MethodInstance && (seen[string("mi ", objectid(mi), objectid(b.sig))] = (mi.specTypes, b.sig))
        end
    end
end
order = sort!(collect(keys(seen)))
P = [seen[k] for k in order[SHARD[1]:SHARD[2]:end]]
foreach(println, first(ERRS, 15)); println(length(ERRS), " errors"); println("recorded ", length(RECORDED), ", distinct ", length(seen))
free(t) = Base.has_free_typevars(t)
c = Count(); nfree = 0
for (x, y) in P
    free(x) || free(y) ? (global nfree += 1; julia_sub(x, y) == model_sub(x, y) || println("  free: ", x, "  <:  ", y)) : check!(c, x, y)
end
println("free type variables in the query: ", nfree)
report("test/" * FILE, c)
jsub(a, b) = julia_sub(a, b)
msub_(a, b) = model_sub(a, b)

if "ablate" in ARGS
    J = [jsub(x, y) for (x, y) in P]
    for f in sort(collect(keys(FEATURES)))
        FEATURES[f] = false
        bad = Int[]
        for (k, (x, y)) in enumerate(P)
            m = msub_(x, y)
            m isa Bool && J[k] isa Bool && m != J[k] && push!(bad, k)
        end
        FEATURES[f] = true
        exm = isempty(bad) ? "" : (k = argmin(k -> length(string(P[k][1], P[k][2])), bad); string(P[k][1], "  <:  ", P[k][2], "  julia=", J[k]))
        println("  without ", rpad(f, 15), ": +", length(bad), "   ", exm[1:min(end, 200)])
    end
end
