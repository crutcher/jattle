# rnd.jl GENERATOR START STEP SECONDS [SIZES]: random loops, by Julia and by the engine.
include(joinpath(@__DIR__, "../tr/run.jl"))
@ccall Run.LIB.lanes_poison(true::Bool)::Cvoid      # nothing may lean on what an earlier run left in the registers
using Random
const T0 = time()
struct P; x::Float64; k::Int32; b::Bool; end
Base.zero(::Type{P}) = P(0.0, 0, false)
const GEN = ARGS[1]; popfirst!(ARGS); include("gen$GEN.jl")
bytes(x::T) where T = isprimitivetype(T) ? reinterpret(Graph.uty(T), x) : x isa Array ? (isprimitivetype(eltype(x)) ? copy(reinterpret(Graph.uty(eltype(x)), x)) : map(bytes, x)) : [bytes(getfield(x, i)) for i in 1:nfields(x)]
clean(x::Tuple) = map(clean, x); clean(x) = (typeof(x), bytes(x))
nn(x::Union{Float64,Float32}) = isnan(x) ? oftype(x, NaN) : x; nn(x::Tuple) = map(nn, x); nn(x::Array) = map(nn, x); nn(x::P) = P(nn(x.x), x.k, x.b); nn(x) = x
kindof(e) = e isa Run.Failed ? e.kind : string(nameof(typeof(e)))
function outcome(f, args)
    r = try; Base.invokelatest(f, args...); catch e; e isa Run.GaveUp && return ("gave up", e.why); "!" * kindof(e); end
    (r, args)
end
strict(o) = (o[1] isa String ? o[1] : clean(o[1]), map(clean, o[2])); loose(o) = (o[1] isa String ? o[1] : clean(nn(o[1])), map(clean, map(nn, o[2])))
# Julia doesn't promise the sign of a NaN, and `copysign` makes a number of it: `cs` takes a NaN's sign as plus.
cs(x, y) = copysign(x, isnan(y) ? Base.one(y) : y)
function one(seed; sizes=(1, 7, 64, 511, 512, 513, 1025))
    r = one_(randomloop(seed)...; sizes); r[1] == "DIFFERS" && occursin("copysign(", r[3]) || return r
    q = one_(replace(r[3], "copysign(" => "cs("), randomloop(seed)[2]; sizes); q[1] == "DIFFERS" ? r : ("nansign", r[2], r[3])
end
function one_(src, mk; sizes=(1, 7, 64, 511, 512, 513, 1025))
    f = Core.eval(Main, Meta.parse("let; " * src * "; end"))
    A = mk(8, 0)
    t = try; Run.translate(f, Base.typesof(A...)); catch e
        return ("CRASH", first(sprint(showerror, e), 200), src); end
    any(w -> contains(w, "TRANSLATOR BROKE"), t.whys) && return ("CRASH", join(unique(t.whys), " | "), src)
    all(isnothing, t.loops) && return ("no", join(unique(t.whys), " | "), src)
    st = "same"; note = ""; gave = 0; tot = 0
    for v in 0:3, n in sizes
        a = outcome(f, mk(n, v)); b = outcome(t.f, mk(n, v)); tot += 1
        if b[1] == "gave up"; gave += 1; st == "same" && (note = b[2]); continue; end
        isequal(strict(a), strict(b)) && continue
        l = isequal(loose(a), loose(b))
        l && (st == "same" && (st = "nanbits"; note = "n=$n v=$v"); continue)
        st = "DIFFERS"; note = "n=$n v=$v julia=$(a[1] isa String ? a[1] : first(repr(a[1]),60)) engine=$(b[1] isa String ? b[1] : first(repr(b[1]),60)) arrays=$([k for k in eachindex(a[2]) if !isequal(clean(nn(a[2][k])), clean(nn(b[2][k])))])"
        break
    end
    st == "same" && gave > 0 && (st = "gives up"; note = "$gave of $tot: $note")
    kind = join([d === nothing ? "-" : d.loop.lanes == 0 ? "order" : "lanes" for d in t.loops], " ")
    (st, kind * " " * note, src)
end
if ARGS[1] == "seeds"
    for a in ARGS[2:end]; r = try; one(parse(Int, a)); catch e; ("HARNESS", first(sprint(showerror, e), 300), ""); end; println("SEED $a ", r[1], " # ", replace(first(r[2], 300), '\n' => ' ')); get(ENV, "SRC", "") == "" || println(r[3]); flush(stdout); end
elseif ARGS[1] != "none" && length(ARGS) >= 3
    s = parse(Int, ARGS[1]); step = parse(Int, ARGS[2]); secs = parse(Float64, ARGS[3])
    while time() - T0 < secs
        println("START ", s); flush(stdout)
        r = try; one(s); catch e; ("HARNESS", first(sprint(showerror, e), 300), ""); end
        println("SEED $s ", r[1], " # ", replace(r[2], '\n' => ' ')); flush(stdout)
        global s += step
    end
    println("END ", s)
end
