# RFC 05 review: run Julia 1.14.0-rc1's own test/subtype.jl with every `<:`-style query recorded, then
# compare model.jl with rc1 on each distinct recorded pair. The test file is read from the Julia checkout
# at the tag (set JULIA_SRC to another checkout). Add `ablate` to switch each feature off in turn.
#   ~/.juliaup/bin/julia +1.14.0-rc1 --startup-file=no harvest.jl [ablate]
include(joinpath(@__DIR__, "model.jl"))
using .SubModel, Serialization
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
    f === :issub || f === :<: ? a <: b : f === :>: ? a >: b : f === :issub_strict ? (a <: b && !(b <: a)) :
    f === :isequal_type ? (a <: b && b <: a) : f === :notequal_type ? !(a <: b && b <: a) : error()
end
const QFUNS = (:issub, :issub_strict, :isequal_type, :notequal_type, :<:, :>:)
function rw(e, decl = false)
    e isa Expr || return e
    h = e.head
    if !decl && h === :call && length(e.args) == 3 && e.args[1] in QFUNS
        return Expr(:call, GlobalRef(Sandbox, :REC), QuoteNode(e.args[1]), rw(e.args[2]), rw(e.args[3]))
    end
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
src = read(`git -C $(get(ENV, "JULIA_SRC", "../julia")) show v1.14.0-rc1:test/subtype.jl`, String)
ex = rw(Meta.parseall(src))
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
P = collect(values(seen))
foreach(println, first(ERRS, 15)); println(length(ERRS), " errors"); println("recorded ", length(RECORDED), ", distinct ", length(P))
jsub(a, b) = try a <: b catch e; :error end
msub_(a, b) = try msub(a, b) catch e; e isa SubModel.Unsupported ? Symbol("U:", e.what) : Symbol("crash:", typeof(e)) end
nb = 0; nc = 0; other = Dict{Any,Int}(); bads = Any[]
for (x, y) in P
    j = jsub(x, y); m = msub_(x, y)
    if j isa Bool && m isa Bool
        global nc += 1
        j != m && (global nb += 1; push!(bads, (x, y, j, m)))
    else
        k = (j isa Bool ? :ok : j, m isa Bool ? :ok : m); other[k] = get(other, k, 0) + 1
    end
end
sort!(bads, by = b -> length(string(b[1], b[2])))
for (x, y, j, m) in first(bads, 40)
    println("  BAD ", x, "  <:  ", y, "   julia=", j, " model=", m, "   free:", Base.has_free_typevars(x) || Base.has_free_typevars(y))
end
println("compared ", nc, ", disagreements ", nb, " (with free typevars in inputs: ", count(b -> Base.has_free_typevars(b[1]) || Base.has_free_typevars(b[2]), bads), "), not compared ", other)

if get(ARGS, 1, "") == "ablate"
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
