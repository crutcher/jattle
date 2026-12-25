# check.jl FILE [names..]: every loop of the set by Julia and by the engine, on the same inputs: results, changed arrays and errors, by bits.
include("run.jl"); @ccall Run.LIB.lanes_poison(true::Bool)::Cvoid      # nothing may lean on what an earlier run left in the registers
file = ARGS[1]; include(joinpath(pwd(), file)); @isdefined(LoopSet) || (const LoopSet = LoopSealed)
const S = LoopSet
bytes(x::T) where T = isprimitivetype(T) ? reinterpret(Graph.uty(T), x) : x isa String ? codeunits(x) : x isa BitArray ? (copy(x.chunks), length(x)) :
    x isa Array ? (isprimitivetype(eltype(x)) ? copy(reinterpret(Graph.uty(eltype(x)), x)) : map(bytes, x)) : [bytes(getfield(x, i)) for i in 1:nfields(x)]
clean(x::Tuple) = map(clean, x); clean(x) = bytes(x)
kindof(e) = e isa Run.Failed ? e.kind : string(nameof(typeof(e)))
function outcome(f, args)
    r = try; clean(f(args...)); catch e; e isa Run.GaveUp && return ("gave up", e.why); kindof(e); end
    (r, map(clean, args))
end
only = Symbol(get(ENV, "ONLY", "nothing")); only = only === :nothing ? nothing : only
for M in S.ENTRIES
    n = string(nameof(M)); length(ARGS) > 1 && !(n in ARGS[2:end]) && continue
    print(rpad(n, 20)); flush(stdout)
    try
        T = Base.typesof(M.args(64)...)
        t = Run.translate(M.f, T; only)
        made = [d for d in t.loops if d !== nothing]
        if !isempty(made)
            res = String[]
            for (lab, mk) in (("args", M.args), (isdefined(M, :bad) ? "bad" : "", isdefined(M, :bad) ? M.bad : M.args)), sz in (1, 7, 64, 100, 1003, 4096, 20011)
                lab == "" && continue
                a, b = outcome(M.f, mk(sz)), outcome(t.f, mk(sz))
                isequal(a, b) || push!(res, "$lab $sz: " * (b[1] == "gave up" ? "gave up, $(b[2])" : a[1] isa String || b[1] isa String ? "$(a[1] isa String ? a[1] : "value"), engine $(b[1] isa String ? b[1] : "value")" : isequal(a[1], b[1]) ? "arrays differ" : "values differ"))
            end
            print(isempty(res) ? "same bits  " : all(contains(": gave up"), res) ? "GIVES UP   " : "DIFFERS    ")
            print(join([d === nothing ? "-" : d.loop.lanes == 0 ? "in order" : "lanes" for d in t.loops], " "), "  ")
            isempty(res) || print(first(res, 3))
        else print("no         "); end
        println("  ", join([w for w in t.whys if w != ""], " | "))
    catch e
        println("ERROR ", first(sprint(showerror, e), 300)); get(ENV, "TRACE", "") == "" || Base.show_backtrace(stdout, catch_backtrace()); println()
    end
end
