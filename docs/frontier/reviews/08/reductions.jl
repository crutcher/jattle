# RFC 08 review: which reductions vary with the command line, and does `--compile=min` evaluate
# `@simd` sequentially? Prints one line per case: name, then the result's bits in hex.
# Run under several command lines and diff the outputs (see run_reductions.sh).
using Random
bits(x::Float64) = string(reinterpret(UInt64, x), base=16, pad=16)
bits(x::Float32) = string(reinterpret(UInt32, x), base=16, pad=8)
bits(x) = string(x)

# Model 1: Julia's pairwise sum (reduce.jl:252-277, :439-460) with every leaf evaluated in order.
function seqleaf(f, op, A, i1, i2, blk)
    if i1 == i2
        return f(A[i1])
    elseif i2 - i1 < blk
        v = op(f(A[i1]), f(A[i1+1]))
        for i in i1+2:i2            # no @simd: the order is fixed
            v = op(v, f(A[i]))
        end
        return v
    else
        m = i1 + (i2 - i1) >> 1
        return op(seqleaf(f, op, A, i1, m, blk), seqleaf(f, op, A, m+1, i2, blk))
    end
end
function pairwise_seq(f, op, A; blk=1024)
    n = length(A)
    n < 16 && return foldl(op, map(f, A))  # the short-array path is a plain loop
    return seqleaf(f, op, A, 1, n, blk)
end
# A user-written @simd loop, compiled fresh in every mode.
function usersimd(A)
    s = zero(eltype(A))
    @simd for i in eachindex(A)
        @inbounds s += A[i]
    end
    s
end

rng = Xoshiro(2026)
for T in (Float64, Float32)
    for n in (10, 15, 16, 100, 1000, 1024, 1025, 2048, 4096, 4097, 10_000, 100_000)
        for (gen, v) in (("harm", T[1/i for i in 1:n]), ("rand", rand(rng, T, n) .- T(0.5)))
            tag = "$T $gen n=$n"
            println(tag, " sum         ", bits(sum(v)))
            println(tag, " model       ", bits(pairwise_seq(identity, +, v)))
            println(tag, " foldl       ", bits(foldl(+, v)))
            println(tag, " usersimd    ", bits(usersimd(v)))
            println(tag, " sum(abs2)   ", bits(sum(abs2, v)))
            println(tag, " model(abs2) ", bits(pairwise_seq(abs2, +, v)))  # sum uses add_sum: block 1024
            println(tag, " mr(abs2,+)  ", bits(mapreduce(abs2, +, v)))
            println(tag, " model(mr)   ", bits(pairwise_seq(abs2, +, v; blk=4096)))  # reduce.jl:314
            println(tag, " prod(1+x/n) ", bits(prod(x -> 1 + x/n, v)))
            println(tag, " model(prod) ", bits(pairwise_seq(x -> 1 + x/n, *, v)))
            println(tag, " mapreduce   ", bits(mapreduce(x -> 2x, +, v)))
            println(tag, " maximum     ", bits(maximum(v)))
            println(tag, " minimum     ", bits(minimum(v)))
        end
    end
end
