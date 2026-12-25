# inputs.jl PART PARTS SECONDS [SEED]: every loop of the 42 on inputs changed at random (floats by about 1%, integers by one, places exchanged,
# a value taken out of range now and then), Julia against the engine, by bits: the result, the arrays, and the error.
include("../tr/run.jl"); include("../set/set.jl"); include("../set/sealed.jl"); using Random
@ccall Run.LIB.lanes_poison(true::Bool)::Cvoid      # nothing may lean on what an earlier run left in the registers
const PART, PARTS = parse.(Int, ARGS[1:2]); const SECS = parse(Float64, ARGS[3]); const rng = Xoshiro(length(ARGS) > 3 ? parse(Int, ARGS[4]) : 7)
few(x) = rand(rng, 1:max(1, length(x) ÷ 50))
nudge(v::T) where T<:AbstractFloat = (k = rand(rng, 1:4000); k == 1 ? T(NaN) : k == 2 ? T(Inf) : k == 3 ? -v : k == 4 ? zero(T) : v * (1 + T(0.01) * randn(rng, T)))
nudge(v::Complex{T}) where T = Complex{T}(nudge(v.re), nudge(v.im)); nudge(v::Bool) = v; nudge(v) = v
swap!(y) = (length(y) > 1 && for _ in 1:few(y); i, j = rand(rng, eachindex(y), 2); y[i], y[j] = y[j], y[i]; end; y)
change(x::Array{T}) where T<:Union{AbstractFloat,Complex} = (y = map(nudge, x); rand(rng) < 0.5 ? swap!(y) : y)
change(x::Array{Bool}) = (y = copy(x); isempty(y) || for _ in 1:few(y); i = rand(rng, eachindex(y)); y[i] = !y[i]; end; y)
const KEEP = Ref(false)       # a loop with `@inbounds` promises that its indices are right
change(x::Array{T}) where T<:Integer = KEEP[] ? copy(x) : (y = swap!(copy(x)); isempty(y) || rand(rng) < 0.5 || for _ in 1:few(y); i = rand(rng, eachindex(y)); y[i] += rand(rng, (one(T), -one(T))); end; y)
change(x::Array{T}) where T = isbitstype(T) ? swap!(copy(x)) : map(change, x)
change(x::AbstractFloat) = rand(rng) < 0.5 ? x : nudge(x); change(x::BitArray) = swap!(copy(x)); change(x::Tuple) = map(change, x); change(x::String) = String(swap!(collect(codeunits(x)))); change(x) = x
nn(x::Union{Float64,Float32}) = isnan(x) ? oftype(x, NaN) : x; nn(x) = x
b_(x::T, h) where T = isprimitivetype(T) ? (y = h(x); reinterpret(Graph.uty(T), y)) : x isa Array ? map(v -> b_(v, h), x) : x isa BitArray ? copy(x.chunks) : x isa String ? codeunits(x) : [b_(getfield(x, i), h) for i in 1:nfields(x)]
b_(x::Tuple, h) = map(v -> b_(v, h), x)
out(f, a) = (r = try; Some(f(a...)); catch e; e isa Run.GaveUp ? "gave up" : e isa Run.Failed ? e.kind : string(nameof(typeof(e))); end; (r, a))
view_(o, h) = (o[1] isa String ? o[1] : (typeof(o[1].value), b_(o[1].value, h)), map(v -> b_(v, h), o[2]))
Ms = [LoopSet.ENTRIES; LoopSealed.ENTRIES]; mine = [M for (k, M) in enumerate(Ms) if k % PARTS == PART]
for (m, M) in enumerate(mine)
    nm = rpad(string(nameof(M)), 20); t = Run.translate(M.f, Base.typesof(M.args(64)...)); all(isnothing, t.loops) && (println(nm, "no"); continue)
    KEEP[] = occursin("Sparse", nm) || occursin("SpM", nm); bad = nan = tot = errs = gave = 0; t0 = time(); why = ""
    while time() - t0 < SECS
        n = rand(rng, (1, 2, 7, 64, 200, 511, 512, 513, 700, 1025, 1600)); a = try; map(change, M.args(n)); catch; continue; end; b = deepcopy(a); c = deepcopy(a)
        x = out(M.f, a); y = out(t.f, b); y[1] == "gave up" && (gave += 1; continue); tot += 1; x[1] isa String && (errs += 1)
        isequal(view_(x, identity), view_(y, identity)) && continue
        isequal(view_(x, nn), view_(y, nn)) ? (nan += 1) : (bad += 1; why == "" && (why = "n=$n julia $(x[1] isa String ? x[1] : "value") engine $(y[1] isa String ? y[1] : "value")"))
    end
    println(nm, bad == 0 ? "ok     " : "WRONG  ", "$tot runs, $bad wrong, $nan differ in a NaN's bits, $errs with an error, $gave gave up  ", why); flush(stdout)
end
