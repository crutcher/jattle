# time.jl FILE N names: seconds for one run at size N: Julia on one core, and the GPU with the arrays moved in and out; storing at once (and taking back
# what later lanes stored) against two passes (first look for the first event, then store). Medians of 5. This machine is shared: a hint, not a result.
include("run.jl"); include(joinpath(pwd(), ARGS[1])); @isdefined(LoopSet) || (const LoopSet = LoopSealed); const N = parse(Int, ARGS[2])
med(v) = sort(v)[(length(v)+1)÷2]
println(rpad("name", 20), lpad("julia ms", 10), lpad("gpu ms", 10), lpad("ratio", 8), " | ", lpad("in", 8), lpad("lanes", 8), lpad("out", 8), " | ", lpad("lanes, two passes", 18), "  same bits")
bits(x) = x isa AbstractArray ? (isprimitivetype(eltype(x)) ? collect(reinterpret(UInt8, vec(collect(x)))) : x) : x
for n in ARGS[3:end]
    M = getfield(LoopSet, Symbol(n)); a = M.args(N); t = Run.translate(M.f, Base.typesof(M.args(64)...)); w = deepcopy(a); M.f(M.args(64)...); try t.f(M.args(64)...) catch end
    re!(w, a) = for (x, y) in zip(w, a); x isa Array && copyto!(x, y); end
    tj = Float64[]; r = nothing; for _ in 1:3; re!(w, a); push!(tj, @elapsed r = M.f(w...)); end; w1 = deepcopy(w)
    res = map((true, false)) do single
        Gpu.SINGLEPASS[] = single; ts = Float64[]; parts = Vector{Float64}[]; s = nothing
        for _ in 1:5; re!(w, a); fill!(Gpu.TIMES, 0); push!(ts, @elapsed s = t.f(w...)); push!(parts, copy(Gpu.TIMES)); end
        (med(ts), [med([p[k] for p in parts]) for k in 1:3], isequal(map(bits, w), map(bits, w1)) && isequal(r isa AbstractArray ? bits(r) : r, s isa AbstractArray ? bits(s) : s))
    end
    f(x) = lpad(round(1e3x; digits=2), 8)
    println(rpad(n, 20), lpad(round(1e3med(tj); digits=1), 10), lpad(round(1e3res[1][1]; digits=1), 10), lpad(round(med(tj) / res[1][1]; digits=1), 8), " | ", join(f.(res[1][2])), " | ", lpad(f(res[2][2][2]), 18), "  ", res[1][3] && res[2][3])
end
