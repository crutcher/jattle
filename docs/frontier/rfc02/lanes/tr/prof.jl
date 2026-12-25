# prof.jl FILE NAME N [TOP]: which instructions take the time: nanoseconds for one call, by the clock of the machine (24 MHz, so summed over many calls).
ENV["LANES_LIB"] = joinpath(@__DIR__, "../engine/liblanes_prof.dylib")
include("run.jl"); include(joinpath(pwd(), ARGS[1])); @isdefined(LoopSet) || (const LoopSet = LoopSealed); const M = getfield(LoopSet, Symbol(ARGS[2])); const N = parse(Int, ARGS[3]); const TOP = parse(Int, get(ARGS, 4, "40"))
let a0 = M.args(N), t = Run.translate(M.f, Base.typesof(a0...)), out = zeros(UInt64, 4096), total = zeros(UInt64, 4096), reps = 0, start = time()
    t.f(M.args(N)...)
    while time() - start < 1.5; w = deepcopy(a0); @ccall Run.LIB.lanes_prof(out::Ptr{UInt64})::Cvoid; t.f(w...); @ccall Run.LIB.lanes_prof(out::Ptr{UInt64})::Cvoid; total .+= out; reps += 1; end
    ns = total .* (1000 / 24) ./ reps; made = [d for d in t.loops if d !== nothing]; d = made[argmax([length(d.loop.prog.text) for d in made])]
    println("total $(round(sum(ns))) ns, $(reps) calls; places are those of the longest program")
    for k in sort(sortperm(ns; rev=true)[1:TOP]); println(rpad(round(ns[k]; digits=1), 10), rpad(string(round(100 * ns[k] / sum(ns); digits=1), "%"), 7), k <= length(d.loop.prog.text) ? d.loop.prog.text[k] : "?"); end
end
