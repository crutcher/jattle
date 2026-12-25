# SEALED: 12 of the 42 loops of pool.jl, drawn by split.jl with seed 20261225.
# Written by split.jl; the form is that of pool.jl.

module LoopSealed

module Inputs

export bits, int, flt, flt32, bell, spots, side, side3

"splitmix64 of the index i in stream k"
function bits(k::Integer, i::Integer)
    z = ((k % UInt64) << 40 + (i % UInt64)) * 0x9e3779b97f4a7c15
    z = (z ⊻ (z >> 30)) * 0xbf58476d1ce4e5b9
    z = (z ⊻ (z >> 27)) * 0x94d049bb133111eb
    return z ⊻ (z >> 31)
end

"an Int in lo:hi"
int(k, i, lo, hi) = lo + Int(bits(k, i) % UInt64(hi - lo + 1))

"a Float64 in [lo, hi), a multiple of 2^-32, for integers lo and hi"
flt(k, i, lo, hi) = Float64(lo * 2^32 + Int(bits(k, i) >> 32) * (hi - lo)) / 2.0^32

"a Float32 in [lo, hi], a multiple of 2^-q, for integers lo and hi"
flt32(k, i, lo, hi, q) = Float32(int(k, i, lo * 2^q, hi * 2^q)) / 2.0f0^q

"a Float64 with a bell-shaped distribution around 0, standard deviation 1.15, within ±4"
bell(k, i) = flt(k, 4i, -1, 1) + flt(k, 4i + 1, -1, 1) + flt(k, 4i + 2, -1, 1) + flt(k, 4i + 3, -1, 1)

"the places of the offending elements among n: all past the middle"
spots(n) = unique((5n ÷ 8 + 1, 3n ÷ 4 + 1, n))

"the smallest m with m^2 >= n, and with m^3 >= n"
side(n) = (m = 1; while m^2 < n; m += 1; end; m)
side3(n) = (m = 1; while m^3 < n; m += 1; end; m)

end # Inputs

module XoshiroFill
# Random/src/Random.jl:280, `rand!` for an array, with the generator of Random/src/Xoshiro.jl:250
# and the conversion to a float of Random/src/Xoshiro.jl:293; the state is a plain mutable struct.
using ..Inputs

mutable struct Xoshiro
    s0::UInt64
    s1::UInt64
    s2::UInt64
    s3::UInt64
end

@inline getstate(x::Xoshiro) = (x.s0, x.s1, x.s2, x.s3)
@inline setstate!(x::Xoshiro, s) = ((x.s0, x.s1, x.s2, x.s3) = s; x)

@inline function rand(x::Xoshiro, ::Type{UInt64})
    s0, s1, s2, s3 = getstate(x)
    tmp = s0 +% s3
    res = ((tmp << 23) | (tmp >> 41)) +% s0
    t = s1 << 17
    s2 ⊻= s0
    s3 ⊻= s1
    s1 ⊻= s2
    s0 ⊻= s3
    s2 ⊻= t
    s3 = s3 << 45 | s3 >> 19
    setstate!(x, (s0, s1, s2, s3))
    res
end

@inline _uint2float(i::UInt64, ::Type{Float64}) = Float64(i >>> 11) * 0x1.0p-53

rand(x::Xoshiro, ::Type{Float64}) = _uint2float(rand(x, UInt64), Float64)

function rand!(rng::Xoshiro, A::AbstractArray{T}) where T
    for i in eachindex(A)
        @inbounds A[i] = rand(rng, T)
    end
    A
end

const f = rand!
# n: n turns, one for each random number; the state of the generator changes too
args(n) = (Xoshiro(bits(1, 1), bits(1, 2), bits(1, 3), bits(1, 4)), zeros(n))
end # XoshiroFill

module SparseMatVec
# SparseArrays/src/matmul.jl:199, `_spmatmul!`; for one right-hand side, and the three vectors
# of the sparse matrix are arguments.
using ..Inputs

nzrange(colptr, col) = @inbounds colptr[col]:(colptr[col+1]-1)

function spmul!(C::AbstractVector, colptr, rv, nzv, B::AbstractVector, α)
    @inbounds for col in eachindex(B)
        αxj = B[col] * α
        for j in nzrange(colptr, col)
            rvj = rv[j]
            C[rvj] = muladd(nzv[j], αxj, C[rvj])
        end
    end
    return C
end

const f = spmul!
# n: about n stored entries (turns of the inner loop), in n/5 columns of 0 to 10 entries
function args(n)
    m = cld(n, 5) + 1
    colptr, rowval = [1], Int[]
    for col in 1:m
        k = int(1, col, 0, 10)
        append!(rowval, sort!(unique(int(2, 16col + j, 1, m) for j in 1:k)))
        push!(colptr, length(rowval) + 1)
    end
    nzval = [flt(3, j, -2, 2) for j in 1:length(rowval)]
    return ([flt(4, i, 0, 1) for i in 1:m], colptr, rowval, nzval, [flt(5, i, -1, 1) for i in 1:m], 0.75)
end
end # SparseMatVec

module Utf8Length
# base/strings/string.jl:617, `_length_continued`, the length of a String; only for a String.
using ..Inputs
using Base: @propagate_inbounds

@propagate_inbounds function _length_continued(s::String, i::Int, n::Int, c::Int)
    i < n || return c
    b = codeunit(s, i)
    while true
        while true
            (i += 1) ≤ n || return c
            0xc0 ≤ b ≤ 0xf7 && break
            b = codeunit(s, i)
        end
        l = b
        b = codeunit(s, i) # cont byte 1
        c -= (x = b & 0xc0 == 0x80)
        x & (l ≥ 0xe0) || continue

        (i += 1) ≤ n || return c
        b = codeunit(s, i) # cont byte 2
        c -= (x = b & 0xc0 == 0x80)
        x & (l ≥ 0xf0) || continue

        (i += 1) ≤ n || return c
        b = codeunit(s, i) # cont byte 3
        c -= (b & 0xc0 == 0x80)
    end
end

const f = _length_continued
# n: at least n bytes, of a text with one-, two-, three- and four-byte characters
function args(n)
    io = IOBuffer()
    i = 0
    while position(io) < n
        i += 1
        k = int(1, i, 1, 16)
        c = k <= 11 ? int(2, i, 0x20, 0x7e) : k <= 14 ? int(2, i, 0xa1, 0x3ff) :
            k == 15 ? int(2, i, 0x4e00, 0x9fff) : int(2, i, 0x1f300, 0x1f5ff)
        print(io, Char(c))
    end
    s = String(take!(io))
    return (s, 1, ncodeunits(s), ncodeunits(s))
end
end # Utf8Length

module InvPerm
# base/combinatorics.jl:286, `invperm` of a vector; as it is.
using ..Inputs
using Base: require_one_based_indexing

function invperm(a::AbstractVector)
    require_one_based_indexing(a)
    b = fill!(similar(a), zero(eltype(a))) # mutable vector of zeros
    n = length(a)
    @inbounds for (i, j) in enumerate(a)
        ((1 <= j <= n) && b[j] == 0) ||
            throw(ArgumentError("argument is not a permutation"))
        b[j] = i
    end
    b
end

const f = invperm
# n: n turns, one for each element of the permutation
function args(n)
    a = collect(1:n)
    for i in n:-1:2
        j = int(1, i, 1, i)
        a[i], a[j] = a[j], a[i]
    end
    return (a,)
end
# one number out of range, the others there already
function bad(n)
    a, = args(n)
    s = spots(n)
    for i in s
        a[i] = i == s[1] ? n + 1 : a[1]
    end
    return (a,)
end
end # InvPerm

module FisherZ
# base/special/hyperbolic.jl:261, `atanh`, called for every element of a vector.
using ..Inputs

@noinline atanh_domain_error(x) = throw(DomainError(x, "atanh(x) is only defined for |x| ≤ 1."))

function atanh(x::T) where T <: Union{Float32, Float64}
    isnan(x) && return x

    absx = abs(x)

    if absx > 1
        atanh_domain_error(x)
    end
    if absx < T(0.5)
        # in a)
        t = log1p(T(2)*absx/(T(1)-absx))
    else
        # in b)
        t = log((T(1)+absx)/(T(1)-absx))
    end
    return T(0.5)*copysign(t, x)
end

function fisherz!(z, r)
    for i in eachindex(z, r)
        z[i] = atanh(r[i])
    end
    return z
end

const f = fisherz!
# n: n turns, one for each correlation
args(n) = (zeros(Float32, n), [flt32(1, i, -1, 1, 16) for i in 1:n])
function bad(n)
    z, r = args(n)
    for i in spots(n)
        r[i] = 1 + flt32(2, i, 1, 2, 10)
    end
    return (z, r)
end
end # FisherZ

module Mandelbrot
using ..Inputs

function mandel(c, maxiter)
    z = c
    for k in 1:maxiter
        if abs2(z) > 4
            return k - 1
        end
        z = z^2 + c
    end
    return maxiter
end

function mandelbrot!(img, xs, ys, maxiter)
    for j in eachindex(ys), i in eachindex(xs)
        img[i, j] = mandel(complex(xs[i], ys[j]), maxiter)
    end
    return img
end

const f = mandelbrot!
# n: about n pixels, of 0 to 80 iterations each
function args(n)
    w = side(n)
    h = cld(n, w)
    return (zeros(Int, w, h), range(-2.0, 0.5, length = w + 1)[1:w], range(-1.25, 1.25, length = h + 1)[1:h], 80)
end
end # Mandelbrot

module KMeansAssign
using ..Inputs

function assign!(labels, X, centers)
    inertia = zero(eltype(X))
    for j in axes(X, 2)
        best = 0
        bestdist = typemax(eltype(X))
        for k in axes(centers, 2)
            dist = zero(eltype(X))
            for i in axes(X, 1)
                dist += (X[i, j] - centers[i, k])^2
            end
            if dist < bestdist
                best = k
                bestdist = dist
            end
        end
        labels[j] = best
        inertia += bestdist
    end
    return inertia
end

const f = assign!
# n: n points (turns of the outer loop) of 3 coordinates, against 5 centers
args(n) = (zeros(Int, n), [flt32(i, j, -8, 8, 16) for i in 1:3, j in 1:n], [flt32(10 + i, k, -8, 8, 16) for i in 1:3, k in 1:5])
end # KMeansAssign

module MatMul
using ..Inputs

function matmul!(C, A, B)
    size(A, 2) == size(B, 1) || throw(DimensionMismatch("inner dimensions of A and B must match"))
    size(C) == (size(A, 1), size(B, 2)) || throw(DimensionMismatch("C has the wrong size"))
    for i in 1:size(A, 1)
        for j in 1:size(B, 2)
            s = zero(eltype(C))
            for k in 1:size(A, 2)
                s += A[i, k] * B[k, j]
            end
            C[i, j] = s
        end
    end
    return C
end

const f = matmul!
# n: about n products (turns of the innermost loop), for square matrices of order n^(1/3)
function args(n)
    m = side3(n)
    return (zeros(m, m), [flt(j, i, -1, 1) for i in 1:m, j in 1:m], [flt(1000 + j, i, -1, 1) for i in 1:m, j in 1:m])
end
end # MatMul

module KeplerNewton
using ..Inputs

"Solve Kepler's equation M = E - e sin(E) for the eccentric anomaly E"
function eccentric_anomaly(M, e; tol = 1e-12, maxiter = 50)
    0 <= e < 1 || throw(DomainError(e, "the orbit is not an ellipse"))
    E = e < 0.8 ? M : Float64(π)
    for _ in 1:maxiter
        dE = (E - e * sin(E) - M) / (1 - e * cos(E))
        E -= dE
        if abs(dE) < tol
            return E
        end
    end
    error("Kepler's equation did not converge for M = $M, e = $e")
end

function anomalies!(E, M, e)
    for i in eachindex(E, M, e)
        E[i] = eccentric_anomaly(M[i], e[i])
    end
    return E
end

const f = anomalies!
# n: n orbits, of 2 to 9 Newton steps each (4.6 on average)
args(n) = (zeros(n), [flt(1, i, 0, 6) for i in 1:n], [flt(2, i, 0, 15) / 16 for i in 1:n])
# a hyperbolic orbit first, then a missing measurement
function bad(n)
    E, M, e = args(n)
    s = spots(n)
    for i in s
        i == s[1] ? (e[i] = 1.25) : (M[i] = NaN)
    end
    return (E, M, e)
end
end # KeplerNewton

module IsingMetropolis
using ..Inputs

function xorshift(x::UInt64)
    x ⊻= x << 13
    x ⊻= x >> 7
    x ⊻= x << 17
    return x
end

function metropolis!(spins, β, nflips, seed)
    L = size(spins, 1)
    rng = seed
    M = sum(Int, spins)
    accepted = 0
    for _ in 1:nflips
        rng = xorshift(rng)
        i = Int((rng >> 20) % L) + 1
        rng = xorshift(rng)
        j = Int((rng >> 20) % L) + 1
        s = spins[i, j]
        nb = spins[mod1(i - 1, L), j] + spins[mod1(i + 1, L), j] + spins[i, mod1(j - 1, L)] + spins[i, mod1(j + 1, L)]
        ΔE = 2 * s * nb
        rng = xorshift(rng)
        if ΔE <= 0 || (rng >> 11) * 2.0^-53 < exp(-β * ΔE)
            spins[i, j] = -s
            M -= 2 * s
            accepted += 1
        end
    end
    return M / L^2, accepted
end

const f = metropolis!
# n: n attempted flips, on a square lattice of about n/4 spins
function args(n)
    L = max(3, isqrt(n) ÷ 2)
    return ([Int8(int(j, i, 1, 4) == 1 ? -1 : 1) for i in 1:L, j in 1:L], 0.4375, n, bits(0, 1))
end
end # IsingMetropolis

module TrackLength
using ..Inputs

struct GeoPoint
    lat::Float64
    lon::Float64
end

const EARTH_RADIUS = 6371.0

function haversine(p::GeoPoint, q::GeoPoint)
    φ1, φ2 = deg2rad(p.lat), deg2rad(q.lat)
    Δφ = φ2 - φ1
    Δλ = deg2rad(q.lon - p.lon)
    a = sin(Δφ / 2)^2 + cos(φ1) * cos(φ2) * sin(Δλ / 2)^2
    return 2 * EARTH_RADIUS * asin(sqrt(a))
end

function tracklength(points)
    total = 0.0
    for i in 2:length(points)
        total += haversine(points[i-1], points[i])
    end
    return total
end

const f = tracklength
# n: n legs, between n + 1 points
args(n) = ([GeoPoint(flt(1, i, 30, 60), flt(2, i, -20, 40)) for i in 0:n],)
end # TrackLength

module RecursiveFFT
using ..Inputs

function fft(x)
    N = length(x)
    N == 1 && return copy(x)
    even = fft(x[1:2:end])
    odd = fft(x[2:2:end])
    X = similar(x)
    for k in 1:N÷2
        t = cispi(-2 * (k - 1) / N) * odd[k]
        X[k] = even[k] + t
        X[k+N÷2] = even[k] - t
    end
    return X
end

const f = fft
# n: n points, rounded up to a power of two N (N/2 log2(N) turns of the loop in all)
args(n) = ([complex(flt(1, i, -1, 1), flt(2, i, -1, 1)) for i in 1:nextpow(2, n)],)
end # RecursiveFFT

const ENTRIES = Module[
    XoshiroFill,
    SparseMatVec,
    Utf8Length,
    InvPerm,
    FisherZ,
    Mandelbrot,
    KMeansAssign,
    MatMul,
    KeplerNewton,
    IsingMetropolis,
    TrackLength,
    RecursiveFFT,
]

end # LoopSealed
