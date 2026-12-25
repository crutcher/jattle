# The reduction proviso of the reference profile (ADR 0008, docs/design/fidelity.md, #1535).
#
#   tools/shell/julia_probe.sh tools/julia/reduction_proviso.jl
#
# Under the profile's `-O1`, Julia's float reductions (`sum`, `prod`, `mapreduce`, a user's `@simd`
# loop) add their leaves in source order: the pairwise algorithm of `base/reduce.jl` as it reads. That
# holds only while the system image holds no compiled float `+` or `*` reduction, since compiled code
# in the image runs as it was compiled (at the image's own optimisation level, vectorised). This
# checks, in order:
#   1. the command line is the profile's: `-O1`;
#   2. the image has no compiled specialization of a reduction over a float type with `+` or `*`;
#   3. on data where the orders give different sums, each reduction equals an in-order copy of
#      `base/reduce.jl`'s algorithm, bit for bit.
# It prints a line per check, and exits 1 if any fails. `tests/conformance/regenerate.sh` runs it before
# it writes an expectation, and the bump playbook reruns it (docs/design/fidelity.md, "Version as data").
# Under Julia's default `-O2` the third check fails: that is what it is for.

failed = String[]
check(ok, what) = (println(ok ? "ok    " : "FAIL  ", what); ok || push!(failed, what))

# 1. The command line.
check(Base.JLOptions().opt_level == 1, "the optimisation level is 1 (`-O1`), and it is $(Base.JLOptions().opt_level)")

# 2. Before this file runs any reduction: the image's compiled reductions over floats with `+` or `*`.
reducers = [getfield(Base, n) for n in (:mapreduce_impl, :_mapreduce, :mapreduce, :reduce, :sum, :prod, :_sum, :_prod,
                                        :mapreducedim!, :_mapreducedim!, :mapfoldl_impl, :foldl_impl) if isdefined(Base, n)]
compiled = String[]
for f in reducers, m in methods(f), mi in Base.specializations(m)
    sig = string(mi.specTypes)
    occursin(r"Float(16|32|64)", sig) && occursin(r"add_sum|mul_prod|typeof\(\+\)|typeof\(\*\)", sig) || continue
    ci = isdefined(mi, :cache) ? mi.cache : nothing
    while ci !== nothing
        ci.invoke != C_NULL && push!(compiled, sig)
        ci = isdefined(ci, :next) ? ci.next : nothing
    end
end
foreach(s -> println("      compiled in the image: ", s), compiled)
check(isempty(compiled), "the system image compiles no float `+` or `*` reduction ($(length(compiled)) found)")

# 3. In-order copies of `base/reduce.jl`'s `mapreduce_impl` and `_mapreduce` (1.14.0-rc1), with the
# `@simd` taken out: a plain loop's float adds are never reassociated, at any level.
function in_order(f, op, A, ifirst, ilast, blksize)
    if ifirst == ilast
        return Base.mapreduce_first(f, op, A[ifirst])
    elseif ilast - ifirst < blksize
        v = op(f(A[ifirst]), f(A[ifirst + 1]))
        for i in ifirst+2:ilast
            v = op(v, f(A[i]))
        end
        return v
    else
        imid = ifirst + (ilast - ifirst) >> 1
        return op(in_order(f, op, A, ifirst, imid, blksize), in_order(f, op, A, imid + 1, ilast, blksize))
    end
end
in_order(f, op, A) = in_order(f, op, A, firstindex(A), lastindex(A), Base.pairwise_blocksize(f, op))

# What a vectorised leaf computes: `lanes` accumulators, summed at the end. Only to show that the data
# tell the orders apart, so that check 3 can fail.
function by_lanes(A, lanes)
    acc = zeros(eltype(A), lanes)
    for i in eachindex(A)
        acc[mod1(i, lanes)] += A[i]
    end
    return foldl(+, acc)
end

function simd_loop(A)
    s = zero(eltype(A))
    @simd for i in eachindex(A)
        @inbounds s += A[i]
    end
    return s
end

function plain_loop(A)
    s = zero(eltype(A))
    for i in eachindex(A)
        s += A[i]
    end
    return s
end

# Floats of many magnitudes, from integer arithmetic only (no math function, no RNG).
function data(T, n)
    k = UInt64(0x9e3779b97f4a7c15)
    out = Vector{T}(undef, n)
    for i in 1:n
        k = k * 0x5851f42d4c957f2d + 0x14057b7ef767814f
        out[i] = T(Int64(k >> 11) - (1 << 52)) * T(2)^(Int(k >> 5 & 0x1f) - 68)
    end
    return out
end

near_one(T, n) = T(1) .+ data(T, n) ./ T(2)^24

same(a, b) = a === b
for T in (Float64, Float32)
    v = data(T, 10_000)
    w = near_one(T, 3_000)
    check(!same(in_order(identity, Base.add_sum, v), by_lanes(v, 4)), "$T: the data give a different sum by 4 lanes")
    check(same(sum(v), in_order(identity, Base.add_sum, v)), "$T: sum in order")
    check(same(sum(abs2, v), in_order(abs2, Base.add_sum, v)), "$T: sum(abs2, _) in order")
    check(same(mapreduce(x -> 2x, +, v), in_order(x -> 2x, +, v)), "$T: mapreduce(_, +, _) in order")
    check(same(prod(w), in_order(identity, Base.mul_prod, w)), "$T: prod in order")
    check(same(simd_loop(v), plain_loop(v)), "$T: a user's @simd loop in order")
end

if isempty(failed)
    println("proviso: holds")
else
    println("proviso: fails ($(length(failed)) checks)")
    exit(1)
end
