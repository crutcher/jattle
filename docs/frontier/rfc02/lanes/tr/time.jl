# time.jl FILE OUT TURN NAMES..: times Julia's loop and the engine's in turn, each twice under two names. Every sample gets fresh inputs.
# Set-up runs beside other processes; the timing waits for its turn, so that only one process times at any moment.
include("run.jl"); file, out, turn = ARGS[1], ARGS[2], parse(Int, ARGS[3]); include(joinpath(pwd(), file)); @isdefined(LoopSet) || (const LoopSet = LoopSealed); const S = LoopSet
const CLK = joinpath(@__DIR__, "../mac/c/clock.dylib")
sizes = parse.(Int, split(get(ENV, "SIZES", "4096,65536"), ',')); budget = parse(Float64, get(ENV, "BUDGET", "0.06"))
reset!(w, a) = for (x, y) in zip(w, a); x isa AbstractArray && !(x isa AbstractRange) && copyto!(x, y); end
@noinline function sample(f, w::T) where T
    ccall((:sample_start, CLK), Cvoid, ()); r = f(w...); t = ccall((:sample_ns, CLK), Float64, ()); (t, r)
end
med(v) = (s = sort(filter(>=(0), v)); isempty(s) ? NaN : s[(length(s) + 1) ÷ 2])
jobs = Any[]
for n in ARGS[4:end]
    M = getfield(S, Symbol(n)); a = M.args(64)
    t = try Run.translate(M.f, Base.typesof(a...)) catch e; nothing end
    if t === nothing || all(isnothing, t.loops); println(stderr, "$n: not translated"); continue; end
    B = Base.inferencebarrier; j = Run.Call(M.f); e = t.f
    for sz in sizes; w = M.args(sz); try sample(j, w); sample(e, M.args(sz)) catch; end; push!(jobs, (n, sz, j, e)); end
end
lock_ = out * ".turn"; t0 = time()
touch(out * ".ready.$turn")
while !(isfile(lock_) && strip(read(lock_, String)) == string(turn)); sleep(0.02); time() - t0 > 600 && exit(1); end
io = open(out, "a")
for (n, sz, j, e) in jobs
    M = getfield(S, Symbol(n)); a0 = M.args(sz); w = deepcopy(a0); fs = (j, e, j, e); ts = [Float64[] for _ in fs]
    try
        GC.gc(false); GC.enable(false); start = time_ns(); k = 0
        while k < 5 || (time_ns() - start) < 4e9 * budget && k < 3000
            for (q, f) in enumerate(fs); reset!(w, a0); t, _ = sample(f, w); push!(ts[q], t); end
            k += 1
        end
        println(io, join([n, sz, k, (round(med(v); digits=1) for v in ts)...], ' '))
    catch err; println(io, "$n $sz 0 ", err isa Run.GaveUp ? "gave-up" : typeof(err)); end
    GC.enable(true); flush(io)
end
close(io)
