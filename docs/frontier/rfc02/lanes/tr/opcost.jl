# opcost.jl: what an instruction on 512 lanes costs, in nanoseconds a lane, by the cycle counter.
include("run.jl"); const CLK = joinpath(@__DIR__, "../mac/c/clock.dylib"); const LIB = Run.LIB
v = sort([(k, String(n[3:end])) for (n, k) in Run.names() if startswith(n, "v_")])
cost(k, x) = minimum(begin ccall((:sample_start, CLK), Cvoid, ()); ccall((:lanes_try, LIB), Cvoid, (Csize_t, Csize_t, UInt64), k - 1000, 300, x); t = ccall((:sample_ns, CLK), Float64, ()); t < 0 ? 1e9 : t; end for _ in 1:12) / 300 / 512
for (j, (k, n)) in enumerate(v)
    last_ = j < length(v) ? v[j+1][1] - 1 : k + 3; ks = last_ - k < 30 ? (k:last_) : (k:max(1, (last_ - k) ÷ 12):last_)
    println(rpad(n, 10), join([string(round(cost(q, 0x3ff0000000000000 * (n[1] in "fhcs" && n[1:2] != "sd" && n[1:2] != "sr" && n[1:2] != "si") + 5); digits=3)) for q in ks], " "))
end
