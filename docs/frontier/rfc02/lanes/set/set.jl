# SET: 30 of the 42 loops of pool.jl, drawn by split.jl with seed 20261225.
# Written by split.jl; the form is that of pool.jl.

module LoopSet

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

module InsertionSort
# base/sort.jl:836, `_sort!` for InsertionSort; the keywords lo and hi are arguments here.
using ..Inputs
using Base.Order: Ordering, Forward, lt

function insertionsort!(v::AbstractVector, lo::Integer, hi::Integer, o::Ordering)
    lo_plus_1 = (lo + 1)::Integer
    @inbounds for i = lo_plus_1:hi
        j = i
        x = v[i]
        while j > lo
            y = v[j-1]
            if !(lt(o, x, y)::Bool)
                break
            end
            v[j] = y
            j -= 1
        end
        v[j] = x
    end
    v
end

const f = insertionsort!
# n: about n shifts of an element (turns of the inner loop), in a vector of sqrt(4n) numbers
function args(n)
    m = max(2, isqrt(4n))
    return ([flt(1, i, 0, 100) for i in 1:m], 1, m, Forward)
end
end # InsertionSort

module SearchSorted
# base/sort.jl:184, `searchsortedfirst`, called for every element of a vector.
using ..Inputs
using Base.Order: Ordering, Forward, lt

function searchsortedfirst(v::AbstractVector, x, lo::T, hi::T, o::Ordering)::keytype(v) where T<:Integer
    hi = hi + T(1)
    len = hi - lo
    while len != 0
        half_len = len >>> 0x01
        m = lo + half_len
        if lt(o, @inbounds(v[m]), x)
            lo = m + 1
            len -= half_len + 1
        else
            hi = m
            len = half_len
        end
    end
    return lo
end

function findbins!(bins, edges, xs)
    for i in eachindex(bins, xs)
        bins[i] = searchsortedfirst(edges, xs[i], firstindex(edges), lastindex(edges), Forward)
    end
    return bins
end

const f = findbins!
# n: n searches, in a sorted vector of 1000 edges
function args(n)
    edges = cumsum([flt(1, i, 0, 2) for i in 1:1000])
    return (zeros(Int, n), edges, [flt(2, i, -10, 1010) for i in 1:n])
end
end # SearchSorted

module WelfordVar
# Statistics/src/Statistics.jl:214, `_var` of an iterable; only the branch for an unknown mean.
using ..Inputs

realXcY(x::Real, y::Real) = x*y

function var(iterable, corrected::Bool)
    y = iterate(iterable)
    if y === nothing
        T = eltype(iterable)
        return oftype((abs2(zero(T)) + abs2(zero(T)))/2, NaN)
    end
    count = 1
    value, state = y
    y = iterate(iterable, state)
    # Use Welford algorithm as seen in (among other places)
    # Knuth's TAOCP, Vol 2, page 232, 3rd edition.
    M = value / 1
    S = real(zero(M))
    while y !== nothing
        value, state = y
        y = iterate(iterable, state)
        count += 1
        new_M = M + (value - M) / count
        S = S + realXcY(value - M, value - new_M)
        M = new_M
    end
    return S / (count - Int(corrected))
end

const f = var
# n: n turns, one for each of n + 1 numbers after the first
args(n) = ([37 + bell(1, i) for i in 0:n], true)
end # WelfordVar

module Correlation
# Statistics/src/Statistics.jl:714, `corm`; as it is.
# The Float32 inputs have few bits, so that the sums are exact in any order up to n = 10000.
using ..Inputs
using Base: require_one_based_indexing

clampcor(x::Real) = clamp(x, -1, 1)

function corm(x::AbstractVector, mx, y::AbstractVector, my)
    require_one_based_indexing(x, y)
    n = length(x)
    length(y) == n || throw(DimensionMismatch("inconsistent lengths"))
    n > 0 || throw(ArgumentError("correlation only defined for non-empty vectors"))

    @inbounds begin
        # Initialize the accumulators
        xx = zero(sqrt(abs2(one(x[1]))))
        yy = zero(sqrt(abs2(one(y[1]))))
        xy = zero(x[1] * y[1]')

        @simd for i in eachindex(x, y)
            xi = x[i] - mx
            yi = y[i] - my
            xx += abs2(xi)
            yy += abs2(yi)
            xy += xi * yi'
        end
    end
    return clampcor(xy / max(xx, yy) / sqrt(min(xx, yy) / max(xx, yy)))
end

const f = corm
# n: n turns, one for each pair
function args(n)
    x = [10 + flt32(1, i, -4, 4, 3) for i in 1:n]
    y = [3 + (x[i] - 10) / 2 + flt32(2, i, -2, 2, 4) for i in 1:n]
    return (x, 10.0f0, y, 3.0f0)
end
end # Correlation

module PNorm
# LinearAlgebra/src/generic.jl:623, `generic_normp`; without the tests for `missing`.
using ..Inputs

norm(x::Number) = abs(float(x))
normInf(x) = float(mapreduce(norm, max, x))
normMinusInf(x) = float(mapreduce(norm, min, x))

function normp(x, p)
    (v, s) = iterate(x)::Tuple
    if p > 1 || p < -1 # might need to rescale to avoid overflow
        maxabs = p > 1 ? normInf(x) : normMinusInf(x)
        (iszero(maxabs) || isinf(maxabs)) && return maxabs
        T = typeof(maxabs)
    else
        T = typeof(float(norm(v)))
    end
    spp::promote_type(Float64, T) = p
    if -1 <= p <= 1 || (isfinite(length(x)*maxabs^spp) && !iszero(maxabs^spp)) # scaling not necessary
        sum::promote_type(Float64, T) = norm(v)^spp
        for v in Iterators.rest(x, s)
            sum += norm(v)^spp
        end
        return convert(T, sum^inv(spp))
    else # rescaling
        sum = (norm(v)/maxabs)^spp
        for v in Iterators.rest(x, s)
            sum += (norm(v)/maxabs)^spp
        end
        return convert(T, maxabs*sum^inv(spp))
    end
end

const f = normp
# n: n turns, one for each of n + 1 numbers after the first
args(n) = ([flt(1, i, -5, 5) for i in 0:n], 3)
end # PNorm

module GenericLU
# LinearAlgebra/src/lu.jl:211, `generic_lufact!`; only the pivoting by RowMaximum, and it
# returns the info number instead of an LU object.
using ..Inputs

function lufact!(A::AbstractMatrix{T}, ipiv::AbstractVector{<:Integer}) where {T}
    # Extract values
    m, n = size(A)
    minmn = min(m,n)

    # Initialize variables
    info = 0
    @inbounds begin
        for k = 1:minmn
            # find index max
            kp = k
            if k < m
                amax = abs(A[k, k])
                for i = k+1:m
                    absi = abs(A[i,k])
                    if absi > amax
                        kp = i
                        amax = absi
                    end
                end
            end
            ipiv[k] = kp
            if !iszero(A[kp,k])
                if k != kp
                    # Interchange
                    for i = 1:n
                        tmp = A[k,i]
                        A[k,i] = A[kp,i]
                        A[kp,i] = tmp
                    end
                end
                # Scale first column
                Akkinv = inv(A[k,k])
                for i = k+1:m
                    A[i,k] *= Akkinv
                end
            elseif info == 0
                info = k
            end
            # Update the rest
            for j = k+1:n
                for i = k+1:m
                    A[i,j] -= A[i,k]*A[k,j]
                end
            end
        end
    end
    return info
end

const f = lufact!
# n: about n updates of an element (turns of the innermost loop), in a matrix of order (3n)^(1/3)
function args(n)
    m = side3(3n)
    return ([flt(j, i, -1, 1) for i in 1:m, j in 1:m], zeros(Int, m))
end
end # GenericLU

module TridiagonalLDLt
# LinearAlgebra/src/ldlt.jl:117, `ldlt!` of a SymTridiagonal; it takes the two diagonals.
using ..Inputs

struct ZeroPivotException <: Exception
    info::Int
end

function ldlt!(d::AbstractVector, e::AbstractVector)
    n = length(d)
    @inbounds for i in 1:n-1
        iszero(d[i]) && throw(ZeroPivotException(i))
        new_ei = e[i] / d[i]
        d[i+1] -= new_ei * e[i]
        e[i] = new_ei
    end
    return d, e
end

const f = ldlt!
# n: n turns, for a matrix of order n + 1
args(n) = ([flt(1, i, 2, 6) for i in 1:n+1], [flt(2, i, -1, 1) for i in 1:n])
# rows of zeros, so that the pivot is zero there
function bad(n)
    d, e = args(n)
    for i in spots(n)
        d[i] = 0
        i > 1 && (e[i-1] = 0)
    end
    return (d, e)
end
end # TridiagonalLDLt

module CalendarDays
# Dates/src/accessors.jl:5, `yearmonthday`, called for every day number of a column.
using ..Inputs

function yearmonthday(days)
    z = days + 306; h = 100z - 25; a = fld(h, 3652425); b = a - fld(a, 4)
    y = fld(100b + h, 36525); c = b + z - 365y - fld(y, 4); m = div(5c + 456, 153)
    d = c - div(153m - 457, 5); return m > 12 ? (y + 1, m - 12, d) : (y, m, d)
end

function splitdates!(years, months, days, rata)
    for i in eachindex(rata)
        years[i], months[i], days[i] = yearmonthday(rata[i])
    end
    return years, months, days
end

const f = splitdates!
# n: n turns, one for each day number (from the years 1640 to 2190)
args(n) = (zeros(Int, n), zeros(Int, n), zeros(Int, n), [int(1, i, 600_000, 800_000) for i in 1:n])
end # CalendarDays

module Sha1Blocks
# SHA/src/sha1.jl:14, `transform!`, for every block of a message; the fields of the context are
# arguments, and the message is a vector of words instead of a pointer.
using ..Inputs

const K1 = UInt32[
    0x5a827999, 0x6ed9eba1, 0x8f1bbcdc, 0xca62c1d6
]

lrot(b,x,width) = ((x << b) | (x >> (width - b)))

function Round0(b,c,d)
    return UInt32((b & c) | (~b & d))
end

function Round1And3(b,c,d)
    return UInt32(b ⊻ c ⊻ d)
end

function Round2(b,c,d)
    return UInt32((b & c) | (b & d) | (c & d))
end

function transform!(state, W, message, offset)
    # Buffer is 16 elements long, we expand to 80
    for i in 1:16
        W[i] = bswap(message[offset + i])
    end

    # First round of expansions
    for i in 17:32
        @inbounds begin
            W[i] = lrot(1, W[i-3] ⊻ W[i-8] ⊻ W[i-14] ⊻ W[i-16], 32)
        end
    end

    # Second round of expansions (possibly 4-way SIMD-able)
    for i in 33:80
        @inbounds begin
            W[i] = lrot(2, W[i-6] ⊻ W[i-16] ⊻ W[i-28] ⊻ W[i-32], 32)
        end
    end

    # Initialize registers with the previous intermediate values (our state)
    a = state[1]
    b = state[2]
    c = state[3]
    d = state[4]
    e = state[5]

    # Run our rounds, manually separated into the four rounds
    for i = 1:20
        @inbounds begin
            temp = UInt32(lrot(5, a, 32) + Round0(b,c,d) + e + W[i] + K1[1])
            e = d
            d = c
            c = lrot(30, b, 32)
            b = a
            a = temp
        end
    end

    for i = 21:40
        @inbounds begin
            temp = UInt32(lrot(5, a, 32) + Round1And3(b,c,d) + e + W[i] + K1[2])
            e = d
            d = c
            c = lrot(30, b, 32)
            b = a
            a = temp
        end
    end

    for i = 41:60
        @inbounds begin
            temp = UInt32(lrot(5, a, 32) + Round2(b,c,d) + e + W[i] + K1[3])
            e = d
            d = c
            c = lrot(30, b, 32)
            b = a
            a = temp
        end
    end

    for i = 61:80
        @inbounds begin
            temp = UInt32(lrot(5, a, 32) + Round1And3(b,c,d) + e + W[i] + K1[4])
            e = d
            d = c
            c = lrot(30, b, 32)
            b = a
            a = temp
        end
    end

    state[1] += a
    state[2] += b
    state[3] += c
    state[4] += d
    state[5] += e
end

function update!(state, W, message)
    for offset in 0:16:length(message)-16
        transform!(state, W, message, offset)
    end
    return state
end

const f = update!
# n: about n rounds, 80 for each block of 16 words, at least one block
function args(n)
    state = UInt32[0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476, 0xc3d2e1f0]
    return (state, zeros(UInt32, 80), [bits(1, i) % UInt32 for i in 1:16*cld(n, 80)])
end
end # Sha1Blocks

module FindTrueBits
# base/bitarray.jl:1692, `findall` of a BitArray; only for a BitVector.
using ..Inputs

_blsr(x)= x & (x-1) #zeros the last set bit.

function findall(B::BitVector)
    nnzB = count(B)
    I = Vector{Int}(undef, nnzB)
    nnzB == 0 && return I
    Bc = B.chunks
    Bi = i1 = i = 1
    c = Bc[1]
    @inbounds while true
        while c == 0
            Bi == length(Bc) && return I
            i1 += 64
            Bi += 1
            c = Bc[Bi]
        end

        tz = trailing_zeros(c)
        c = _blsr(c)

        I[i] = i1 + tz
        i += 1
    end
end

const f = findall
# n: about n true bits, among 8n: a third of the 64-bit words are empty, the rest are 3/16 full
function args(n)
    B = falses(8n)
    for i in eachindex(B)
        B[i] = int(1, (i - 1) ÷ 64, 1, 3) > 1 && int(2, i, 1, 16) <= 3
    end
    return (B,)
end
end # FindTrueBits

module CollatzMemo
# test/euler.jl:214, `euler14`, the longest Collatz chain; as it is.
using ..Inputs

function euler14(m)
    c = zeros(Int,m)
    c[1] = 1
    for n::Int64 = 2:m
        nʹ, d = n, 0
        while nʹ > length(c) || c[nʹ] == 0
            nʹ = iseven(nʹ) ? nʹ>>1 : 3nʹ+1
            d += 1
        end
        d += c[nʹ]
        while n > length(c) || c[n] == 0
            n <= length(c) && (c[n] = d)
            n = iseven(n) ? n>>1 : 3n+1
            d -= 1
        end
    end
    argmax(c)
end

const f = euler14
# n: n turns of the outer loop, one for each starting number
args(n) = (n,)
end # CollatzMemo

module NBodyGravity
using ..Inputs

struct Vec3
    x::Float64
    y::Float64
    z::Float64
end

Base.:+(a::Vec3, b::Vec3) = Vec3(a.x + b.x, a.y + b.y, a.z + b.z)
Base.:-(a::Vec3, b::Vec3) = Vec3(a.x - b.x, a.y - b.y, a.z - b.z)
Base.:*(s::Real, a::Vec3) = Vec3(s * a.x, s * a.y, s * a.z)
norm2(a::Vec3) = a.x^2 + a.y^2 + a.z^2

function accelerations!(acc, pos, mass, G, softening)
    for i in eachindex(pos)
        a = Vec3(0.0, 0.0, 0.0)
        for j in eachindex(pos)
            i == j && continue
            r = pos[j] - pos[i]
            d2 = norm2(r) + softening^2
            a += (G * mass[j] / (d2 * sqrt(d2))) * r
        end
        acc[i] = a
    end
    return acc
end

const f = accelerations!
# n: about n pairs (turns of the inner loop), for sqrt(n) bodies
function args(n)
    m = side(n)
    pos = [Vec3(bell(1, i), bell(2, i), bell(3, i)) for i in 1:m]
    return (fill(Vec3(0.0, 0.0, 0.0), m), pos, [flt(4, i, 1, 10) for i in 1:m], 1.0, 0.125)
end
end # NBodyGravity

module Histogram
using ..Inputs

function histogram(data, lo, hi, nbins)
    counts = zeros(Int, nbins)
    outside = 0
    width = (hi - lo) / nbins
    for x in data
        isnan(x) && continue
        if x < lo || x > hi
            outside += 1
            continue
        end
        bin = floor(Int, (x - lo) / width) + 1
        if bin > nbins      # x == hi belongs to the last bin
            bin = nbins
        end
        counts[bin] += 1
    end
    return counts, outside
end

const f = histogram
# n: n numbers, 1 of 50 is NaN and about 1 of 12 is outside
args(n) = ([int(1, i, 1, 50) == 1 ? NaN : bell(2, i) for i in 1:n], -2.0, 2.0, 30)
end # Histogram

module SobelFilter
using ..Inputs

function sobel!(out::Matrix{UInt8}, img::Matrix{UInt8})
    h, w = size(img)
    for x in 2:w-1
        for y in 2:h-1
            gx = Int(img[y-1, x+1]) + 2 * Int(img[y, x+1]) + Int(img[y+1, x+1]) -
                 Int(img[y-1, x-1]) - 2 * Int(img[y, x-1]) - Int(img[y+1, x-1])
            gy = Int(img[y+1, x-1]) + 2 * Int(img[y+1, x]) + Int(img[y+1, x+1]) -
                 Int(img[y-1, x-1]) - 2 * Int(img[y-1, x]) - Int(img[y-1, x+1])
            g = round(Int, sqrt(gx^2 + gy^2))
            out[y, x] = min(g, 255)
        end
    end
    return out
end

const f = sobel!
# n: about n pixels inside the border; a slope with a brighter block and some noise
function args(n)
    s = side(n) + 2
    img = [UInt8(60 + (x + 2y) % 64 + (s ÷ 3 < x < 2s ÷ 3 && y > s ÷ 2 ? 100 : 0) + int(x, y, 0, 15)) for y in 1:s, x in 1:s]
    return (zeros(UInt8, s, s), img)
end
end # SobelFilter

module GameOfLife
using ..Inputs

function neighbours(grid, i, j)
    m, n = size(grid)
    count = 0
    for dj in -1:1, di in -1:1
        di == 0 && dj == 0 && continue
        count += grid[mod1(i + di, m), mod1(j + dj, n)]
    end
    return count
end

function lifestep!(new, grid)
    for j in axes(grid, 2), i in axes(grid, 1)
        alive = neighbours(grid, i, j)
        if grid[i, j]
            new[i, j] = alive == 2 || alive == 3
        else
            new[i, j] = alive == 3
        end
    end
    return new
end

const f = lifestep!
# n: about n cells, a third of them alive
function args(n)
    s = side(n)
    return (fill(false, s, s), [int(j, i, 1, 3) == 1 for i in 1:s, j in 1:s])
end
end # GameOfLife

module SorSweep
using ..Inputs

function sor_sweep!(u, rhs, h, ω)
    change = 0.0
    for j in 2:size(u, 2)-1
        for i in 2:size(u, 1)-1
            old = u[i, j]
            gs = (u[i-1, j] + u[i+1, j] + u[i, j-1] + u[i, j+1] - h^2 * rhs[i, j]) / 4
            u[i, j] = (1 - ω) * old + ω * gs
            change = max(change, abs(u[i, j] - old))
        end
    end
    return change
end

const f = sor_sweep!
# n: about n points inside the border, one sweep
function args(n)
    s = side(n) + 2
    return ([flt(j, i, 0, 1) for i in 1:s, j in 1:s], [flt(1000 + j, i, -1, 1) for i in 1:s, j in 1:s], 0.125, 1.5)
end
end # SorSweep

module LorenzRK4
using ..Inputs

struct State
    x::Float64
    y::Float64
    z::Float64
end

Base.:+(a::State, b::State) = State(a.x + b.x, a.y + b.y, a.z + b.z)
Base.:*(k::Number, a::State) = State(k * a.x, k * a.y, k * a.z)

function lorenz(s::State; σ = 10.0, ρ = 28.0, β = 8 / 3)
    return State(σ * (s.y - s.x), s.x * (ρ - s.z) - s.y, s.x * s.y - β * s.z)
end

function rk4step(g, s, dt)
    k1 = g(s)
    k2 = g(s + dt / 2 * k1)
    k3 = g(s + dt / 2 * k2)
    k4 = g(s + dt * k3)
    return s + dt / 6 * (k1 + 2 * k2 + 2 * k3 + k4)
end

function simulate(s, dt, nsteps)
    path = Vector{State}(undef, nsteps + 1)
    path[1] = s
    for n in 1:nsteps
        s = rk4step(lorenz, s, dt)
        path[n+1] = s
    end
    return path
end

const f = simulate
# n: n time steps
args(n) = (State(flt(1, 1, 0, 2), flt(1, 2, 0, 2), flt(1, 3, 10, 20)), 0.0078125, n)
end # LorenzRK4

module BlackScholes
using ..Inputs

struct EuropeanOption
    strike::Float64
    expiry::Float64
    vol::Float64
    iscall::Bool
end

# Abramowitz and Stegun, 26.2.17
function normcdf(x)
    k = 1 / (1 + 0.2316419 * abs(x))
    poly = 0.31938153 * k - 0.356563782 * k^2 + 1.781477937 * k^3 - 1.821255978 * k^4 + 1.330274429 * k^5
    w = 1 - 1 / sqrt(2π) * exp(-x^2 / 2) * poly
    return x < 0 ? 1 - w : w
end

function price(opt, S, r)
    K, T, σ = opt.strike, opt.expiry, opt.vol
    d1 = (log(S / K) + (r + σ^2 / 2) * T) / (σ * sqrt(T))
    d2 = d1 - σ * sqrt(T)
    if opt.iscall
        return S * normcdf(d1) - K * exp(-r * T) * normcdf(d2)
    else
        return K * exp(-r * T) * normcdf(-d2) - S * normcdf(-d1)
    end
end

function price_book!(prices, book, S, r)
    total = 0.0
    for i in eachindex(book)
        prices[i] = price(book[i], S, r)
        total += prices[i]
    end
    return total
end

const f = price_book!
# n: n options, half of them calls
function args(n)
    book = [EuropeanOption(flt(1, i, 60, 140), flt(2, i, 1, 24) / 8, flt(3, i, 3, 20) / 32, isodd(bits(4, i))) for i in 1:n]
    return (zeros(n), book, 100.0, 0.03125)
end
end # BlackScholes

module Levenshtein
using ..Inputs

function levenshtein(s::String, t::String)
    a, b = collect(s), collect(t)
    m, n = length(a), length(b)
    d = zeros(Int, m + 1, n + 1)
    for i in 1:m
        d[i+1, 1] = i
    end
    for j in 1:n
        d[1, j+1] = j
    end
    for j in 1:n
        for i in 1:m
            if a[i] == b[j]
                d[i+1, j+1] = d[i, j]
            else
                d[i+1, j+1] = 1 + min(d[i, j+1], d[i+1, j], d[i, j])
            end
        end
    end
    return d[m+1, n+1]
end

const f = levenshtein
# n: about n cells of the table (turns of the innermost loop), for two words of sqrt(n) letters;
# the second is the first with a quarter of the letters changed, dropped or doubled
function args(n)
    m = side(n)
    s = [Char('a' + int(1, i, 0, 7)) for i in 1:m]
    t = Char[]
    for i in 1:m
        k = int(2, i, 1, 12)
        k == 1 && continue
        push!(t, k == 2 ? Char('a' + int(3, i, 0, 7)) : s[i])
        k == 3 && push!(t, s[i])
    end
    return (String(s), String(t))
end
end # Levenshtein

module ChiSquareTest
# Numerical Recipes, 6.2: the incomplete gamma function by its series and its continued fraction.
using ..Inputs

function gammaln(x)
    cof = (76.18009172947146, -86.50532032941677, 24.01409824083091,
           -1.231739572450155, 0.1208650973866179e-2, -0.5395239384953e-5)
    y = x
    tmp = x + 5.5
    tmp -= (x + 0.5) * log(tmp)
    ser = 1.000000000190015
    for c in cof
        y += 1
        ser += c / y
    end
    return -tmp + log(2.5066282746310005 * ser / x)
end

function gammaseries(a, x)
    x == 0 && return 0.0
    ap = a
    del = 1 / a
    total = del
    for _ in 1:200
        ap += 1
        del *= x / ap
        total += del
        if abs(del) < abs(total) * 3e-12
            return total * exp(-x + a * log(x) - gammaln(a))
        end
    end
    error("a too large, not converged in 200 terms")
end

function gammafraction(a, x)
    tiny = 1e-300
    b = x + 1 - a
    c = 1 / tiny
    d = 1 / b
    h = d
    for i in 1:200
        an = -i * (i - a)
        b += 2
        d = an * d + b
        abs(d) < tiny && (d = tiny)
        c = b + an / c
        abs(c) < tiny && (c = tiny)
        d = 1 / d
        del = d * c
        h *= del
        if abs(del - 1) < 3e-12
            return exp(-x + a * log(x) - gammaln(a)) * h
        end
    end
    error("a too large, not converged in 200 terms")
end

function gammaq(a, x)
    if x < 0 || a <= 0
        throw(DomainError((a, x), "gammaq needs a > 0 and x >= 0"))
    end
    return x < a + 1 ? 1 - gammaseries(a, x) : gammafraction(a, x)
end

function pvalues!(p, chi2, dof)
    for i in eachindex(p)
        p[i] = gammaq(dof[i] / 2, chi2[i] / 2)
    end
    return p
end

const f = pvalues!
# n: n tests, of 1 to 33 terms each (10 on average)
args(n) = (zeros(n), [flt(1, i, 0, 40) for i in 1:n], [int(2, i, 1, 20) for i in 1:n])
function bad(n)
    p, chi2, dof = args(n)
    for i in spots(n)
        chi2[i] = -chi2[i] - 1
    end
    return (p, chi2, dof)
end
end # ChiSquareTest

module MovingAverageGaps
using ..Inputs

function ema!(out, x, α)
    s = oftype(α, NaN)
    for i in eachindex(out, x)
        if isnan(x[i])          # a gap: hold the last value
            out[i] = s
            continue
        end
        s = isnan(s) ? x[i] : α * x[i] + (1 - α) * s
        out[i] = s
    end
    return out
end

const f = ema!
# n: n samples, 1 of 10 is a gap
args(n) = (zeros(Float32, n), [int(1, i, 1, 10) == 1 ? NaN32 : 20 + flt32(2, i, -4, 4, 12) for i in 1:n], 0.125f0)
end # MovingAverageGaps

module PrimeSieve
using ..Inputs

function sieve(n)
    isprime = fill(true, n)
    isprime[1] = false
    for i in 2:isqrt(n)
        isprime[i] || continue
        for j in i*i:i:n
            isprime[j] = false
        end
    end
    return isprime
end

const f = sieve
# n: the numbers 1 to n (about 1.6n turns of the inner loop at n = 4096)
args(n) = (n,)
end # PrimeSieve

module BesselTable
using ..Inputs

function adaptive_simpson(g, a, b, fa, fm, fb, whole, tol, depth)
    m = (a + b) / 2
    flm = g((a + m) / 2)
    frm = g((m + b) / 2)
    left = (m - a) / 6 * (fa + 4 * flm + fm)
    right = (b - m) / 6 * (fm + 4 * frm + fb)
    δ = left + right - whole
    if depth == 0 || abs(δ) <= 15 * tol
        return left + right + δ / 15
    end
    return adaptive_simpson(g, a, m, fa, flm, fm, left, tol / 2, depth - 1) +
           adaptive_simpson(g, m, b, fm, frm, fb, right, tol / 2, depth - 1)
end

function integrate(g, a, b, tol)
    fa, fm, fb = g(a), g((a + b) / 2), g(b)
    return adaptive_simpson(g, a, b, fa, fm, fb, (b - a) / 6 * (fa + 4 * fm + fb), tol, 20)
end

# J0(x) = 1/π ∫ cos(x sin t) dt from 0 to π
function besselj0_table!(J, xs)
    for i in eachindex(J, xs)
        x = xs[i]
        J[i] = integrate(t -> cos(x * sin(t)), 0.0, Float64(π), 1e-6) / π
    end
    return J
end

const f = besselj0_table!
# n: about n values of the integrand, in n/200 integrals (turns of the loop) of 9 to 385 values each
function args(n)
    m = cld(n, 200)
    return (zeros(m), [flt(1, i, 0, 12) for i in 1:m])
end
end # BesselTable

module CoprimePairs
using ..Inputs

mygcd(a, b) = b == 0 ? a : mygcd(b, a % b)

"Estimate π from the share of coprime pairs, 6/π^2"
function estimate_pi(n)
    coprime = 0
    for a in 1:n, b in 1:n
        if mygcd(a, b) == 1
            coprime += 1
        end
    end
    return sqrt(6 / (coprime / n^2))
end

const f = estimate_pi
# n: about n pairs (turns of the inner loop), of the numbers up to sqrt(n)
args(n) = (side(n),)
end # CoprimePairs

module QuickSort
# Hoare's quicksort, as in Julia's microbenchmarks
using ..Inputs

function qsort!(a, lo, hi)
    i, j = lo, hi
    while i < hi
        pivot = a[(lo+hi)>>>1]
        while i <= j
            while a[i] < pivot
                i += 1
            end
            while a[j] > pivot
                j -= 1
            end
            if i <= j
                a[i], a[j] = a[j], a[i]
                i, j = i + 1, j - 1
            end
        end
        if lo < j
            qsort!(a, lo, j)
        end
        lo, j = i, hi
    end
    return a
end

const f = qsort!
# n: n numbers to sort, with some that are equal (about n log2(n) turns of the inner loops)
args(n) = ([int(1, i, 1, 2n) for i in 1:n], 1, n)
end # QuickSort

module LogisticSGD
using ..Inputs

sigmoid(z) = 1 / (1 + exp(-z))

function sgd_epoch(X, y, w, b, η)
    for i in 1:size(X, 1)
        x = X[i, :]
        p = sigmoid(sum(w .* x) + b)
        err = p - y[i]
        w = w .- η * err .* x
        b -= η * err
    end
    return w, b
end

const f = sgd_epoch
# n: n observations (rows) of 4 features
function args(n)
    X = [bell(j, i) for i in 1:n, j in 1:4]
    y = [X[i, 1] - X[i, 2] / 2 + bell(9, i) / 4 > 0.25 ? 1 : 0 for i in 1:n]
    return (X, y, zeros(4), 0.0, 0.125)
end
end # LogisticSGD

module ResistorTolerance
using ..Inputs

struct Interval
    lo::Float64
    hi::Float64
    function Interval(lo, hi)
        lo <= hi || throw(ArgumentError("the lower bound is above the upper bound"))
        return new(lo, hi)
    end
end

Base.:+(a::Interval, b::Interval) = Interval(a.lo + b.lo, a.hi + b.hi)
function Base.:*(a::Interval, b::Interval)
    p = (a.lo * b.lo, a.lo * b.hi, a.hi * b.lo, a.hi * b.hi)
    return Interval(minimum(p), maximum(p))
end
function Base.inv(a::Interval)
    a.lo <= 0 <= a.hi && throw(DomainError((a.lo, a.hi), "the interval contains zero"))
    return Interval(1 / a.hi, 1 / a.lo)
end

"Bounds of the output of a voltage divider with a load, Vin * R / (R1 + R) with R = R2 || Rload"
function divider!(vout, vin, r1, r2, rload)
    for i in eachindex(vout, r1, r2)
        r = inv(inv(r2[i]) + inv(rload))
        vout[i] = vin * inv(inv(r) * r1[i] + Interval(1, 1))
    end
    return vout
end

const f = divider!
# n: n circuits, resistors with a tolerance of 1/16 or 1/64
function args(n)
    function resistor(k, i)
        r = flt(k, i, 1, 100)
        t = isodd(bits(k + 1, i)) ? 1 / 16 : 1 / 64
        return Interval(r * (1 - t), r * (1 + t))
    end
    return (fill(Interval(0, 0), n), Interval(4.75, 5.25), [resistor(1, i) for i in 1:n], [resistor(3, i) for i in 1:n], Interval(900, 1100))
end
# short circuits: bounds around zero
function bad(n)
    vout, vin, r1, r2, rload = args(n)
    for i in spots(n)
        r2[i] = Interval(-1 / 16, 1 / 16)
    end
    return (vout, vin, r1, r2, rload)
end
end # ResistorTolerance

module ParseIntegers
using ..Inputs

function parse_ints(text)
    numbers = Int[]
    value, negative, ndigits = 0, false, 0
    for (i, c) in pairs(text)
        if '0' <= c <= '9'
            value = 10 * value + (c - '0')
            ndigits += 1
        elseif c == '-' && ndigits == 0 && !negative
            negative = true
        elseif c == ',' || c == '\n'
            ndigits > 0 || throw(ArgumentError("empty field before position $i"))
            push!(numbers, negative ? -value : value)
            value, negative, ndigits = 0, false, 0
        else
            throw(ArgumentError("unexpected character $(repr(c)) at position $i"))
        end
    end
    if ndigits > 0
        push!(numbers, negative ? -value : value)
    end
    return numbers
end

const f = parse_ints
# n: n characters, of numbers with 1 to 6 digits, 8 on a line
function args(n)
    io = IOBuffer()
    i = 0
    while position(io) < n
        i += 1
        print(io, int(2, i, 1, 4) == 1 ? "-" : "", int(3, i, 0, 10^int(1, i, 1, 6) - 1), i % 8 == 0 ? '\n' : ',')
    end
    return (String(take!(io)[1:n]),)
end
# a decimal point and letters among the digits
function bad(n)
    text = collect(args(n)[1])
    s = spots(n)
    for i in s
        text[i] = i == s[1] ? '.' : 'x'
    end
    return (String(text),)
end
end # ParseIntegers

module BilinearSample
using ..Inputs

function bilinear(img, x, y)
    i, j = floor(Int, y), floor(Int, x)
    dy, dx = y - i, x - j
    return (1 - dy) * (1 - dx) * img[i, j] + dy * (1 - dx) * img[i+1, j] +
           (1 - dy) * dx * img[i, j+1] + dy * dx * img[i+1, j+1]
end

function sample!(out, img, xs, ys)
    for k in eachindex(out, xs, ys)
        out[k] = bilinear(img, xs[k], ys[k])
    end
    return out
end

const f = sample!
# n: n points, in an image of 48 by 64 pixels
function args(n)
    img = [flt32(x, y, 0, 1, 8) for y in 1:48, x in 1:64]
    return (zeros(Float32, n), img, [flt32(100, i, 4, 252, 8) / 4 for i in 1:n], [flt32(101, i, 4, 188, 8) / 4 for i in 1:n])
end
# points off the right and the lower side
function bad(n)
    out, img, xs, ys = args(n)
    s = spots(n)
    for i in s
        i == s[1] ? (xs[i] += 64) : (ys[i] += 48)
    end
    return (out, img, xs, ys)
end
end # BilinearSample

module RealizedVolatility
using ..Inputs

function volatility(prices, periods_per_year)
    n = length(prices) - 1
    total = 0.0
    total2 = 0.0
    for i in 2:length(prices)
        r = log(prices[i] / prices[i-1])
        total += r
        total2 += r^2
    end
    mean = total / n
    return sqrt((total2 / n - mean^2) * periods_per_year)
end

const f = volatility
# n: n returns, between n + 1 prices of a random walk; a single return has no volatility (0)
function args(n)
    prices = zeros(n + 1)
    p = 6400
    for i in 0:n
        p = clamp(p + int(1, i, -100, 100), 3200, 12800)
        prices[i+1] = p / 64
    end
    return (prices, 252)
end
# prices with the wrong sign
function bad(n)
    prices, periods = args(n)
    for i in spots(n)
        prices[i+1] = -prices[i+1]
    end
    return (prices, periods)
end
end # RealizedVolatility

const ENTRIES = Module[
    InsertionSort,
    SearchSorted,
    WelfordVar,
    Correlation,
    PNorm,
    GenericLU,
    TridiagonalLDLt,
    CalendarDays,
    Sha1Blocks,
    FindTrueBits,
    CollatzMemo,
    NBodyGravity,
    Histogram,
    SobelFilter,
    GameOfLife,
    SorSweep,
    LorenzRK4,
    BlackScholes,
    Levenshtein,
    ChiSquareTest,
    MovingAverageGaps,
    PrimeSieve,
    BesselTable,
    CoprimePairs,
    QuickSort,
    LogisticSGD,
    ResistorTolerance,
    ParseIntegers,
    BilinearSample,
    RealizedVolatility,
]

end # LoopSet
