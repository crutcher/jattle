# share.jl FILE names: for each loop nest of a loop: the loop whose turns are the lanes (0: none), and the share of the estimated cost that is work on
# columns, in the program that ran on n = 4096. The rest goes lane by lane, or is the same for all lanes.
include("run.jl"); include(joinpath(pwd(), ARGS[1])); @isdefined(LoopSet) || (const LoopSet = LoopSealed)
for n in ARGS[2:end]; M = getfield(LoopSet, Symbol(n)); a = M.args(4096)
    print(rpad(n, 20)); t = try Run.translate(M.f, Base.typesof(a...)) catch; nothing end; t === nothing && (println("broke"); continue)
    all(isnothing, t.loops) && (println("no: ", join(filter(!=(""), t.whys), " | ")); continue)
    try t.f(a...) catch end
    println(join([d === nothing ? "Julia" : d.loop.lanes == 0 ? "in order" : string(round(Int, 100get(Encode.SHARE, d.loop.prog.cost, NaN)), "%") for d in t.loops], "  "), "  ", join(filter(!=(""), t.whys), " | ")); end
