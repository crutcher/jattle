# reduce.jl GENERATOR SEED SECONDS: makes a differing (or crashing) loop smaller and prints it with an input that shows the difference.
const SEEDN = parse(Int, ARGS[2]); const SECS = parse(Float64, ARGS[3]); const GEN_ = ARGS[1]
empty!(ARGS); push!(ARGS, GEN_, "none"); include("rnd.jl")
strip_(x) = x isa Expr ? Expr(x.head, Any[strip_(a) for a in x.args if !(a isa LineNumberNode)]...) : x
const MK = randomloop(SEEDN)[2]
function verdict(fex; sizes=(1, 2, 3, 7, 64, 511, 512, 513, 1025), full=false)
    f = try; Core.eval(Main, Expr(:let, Expr(:block), fex)); catch; return nothing; end
    A = MK(8, 0)
    t = try; Run.translate(f, Base.typesof(A...)); catch e; m = sprint(showerror, e); return ("CRASH", replace(first(m, 60), r"%\d+" => "%")); end
    all(isnothing, t.loops) && return nothing
    for v in 0:3, n in sizes
        a = outcome(f, MK(n, v)); a[1] in ("!UndefVarError", "!MethodError", "!TypeError") && return nothing; b = outcome(t.f, MK(n, v)); b[1] == "gave up" && continue
        isequal(loose(a), loose(b)) && continue
        full && return ("DIFFERS", (n, v, a, b))
        return ("DIFFERS", "")
    end
    nothing
end
count_(x) = x isa Expr ? 1 + sum(count_, x.args; init=0) : 1
"All smaller versions, one change each."
function smaller(x)
    out = Any[]
    x isa Expr || return out
    if x.head === :block
        for k in eachindex(x.args); (y = x.args[k]; y isa Expr && y.head === :(+=)) && continue; push!(out, Expr(:block, x.args[1:k-1]..., x.args[k+1:end]...)); end
    elseif x.head in (:if, :elseif)
        push!(out, x.args[2]); length(x.args) > 2 && (push!(out, x.args[3]); push!(out, Expr(x.head, x.args[1:2]...)))
    elseif x.head === :while
        push!(out, x.args[2]); c = x.args[1]
        if c.head === :&&; push!(out, Expr(:while, c.args[1], x.args[2])); for y in smaller(c.args[2]); push!(out, Expr(:while, Expr(:&&, c.args[1], y), x.args[2])); end; end
        for y in smaller(x.args[2]); push!(out, Expr(:while, c, y)); end
        return out
    elseif x.head === :for; push!(out, x.args[2])
    elseif x.head === :call; append!(out, x.args[2:end]); append!(out, (0, 1, 1.0, 0.0))
    elseif x.head === :ref; append!(out, (0, 1, 1.0, 0.0)); x.args[2] === :i || push!(out, Expr(:ref, x.args[1], :i))
    elseif x.head in (:&&, :||, :comparison); append!(out, x.args); append!(out, (true, false))
    elseif x.head === :tuple; for k in eachindex(x.args); push!(out, Expr(:tuple, x.args[1:k-1]..., x.args[k+1:end]...)); end; end
    for k in eachindex(x.args), y in smaller(x.args[k]); push!(out, Expr(x.head, x.args[1:k-1]..., y, x.args[k+1:end]...)); end
    out
end
src, _ = randomloop(SEEDN)
if startswith(src, "global "); k = findfirst("\nfunction (", src)[1]; Core.eval(Main, Meta.parse("let; " * src[1:k] * "; end")); println(src[1:k]); global src = src[k+1:end]; end
 cur = strip_(Meta.parse(src)); goal = verdict(cur)
goal === nothing && (println("not reproduced"); exit())
again = true
while again && time() - T0 < SECS
    global again = false; cs = sort(filter(y -> count_(y) < count_(cur), smaller(cur.args[2])  .|> (b -> Expr(:function, cur.args[1], b))); by=count_)
    for y in cs
        time() - T0 < SECS || break
        if verdict(y) == goal; global cur = y; again = true; break; end
    end
end
println("==== seed $SEEDN $(goal)$(again ? " (time out)" : "")"); println(cur)
if goal[1] == "DIFFERS"
    (_, (n, v, a, b)) = verdict(cur; full=true); println("n=$n v=$v julia: ", first(repr(a[1]), 100), "  engine: ", first(repr(b[1]), 100))
    for k in 1:length(a[2]); isequal(clean(nn(a[2][k])), clean(nn(b[2][k]))) || println("  arg $k differs at ", first([(j, a[2][k][j], b[2][k][j]) for j in eachindex(a[2][k]) if !isequal(clean(nn(a[2][k][j])), clean(nn(b[2][k][j])))], 3)); end
end
