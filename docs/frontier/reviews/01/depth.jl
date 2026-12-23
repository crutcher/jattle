# RFC 01 review: the depth at which Julia's own recursion overflows, against Verne's fixed 100,000
# (`eval/specs/EvalIr.antt:494`). Run: `julia +1.14.0-rc1 depth.jl N` in a fresh process.
f(n) = n == 0 ? 0 : 1 + f(n - 1)
n = parse(Int, ARGS[1])
r = try f(n) catch e typeof(e) end
println(n, " => ", r)
