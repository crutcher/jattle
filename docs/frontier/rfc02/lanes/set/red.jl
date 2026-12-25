# The wrong answers, in the form of set/mini*.jl. Run: julia check.jl /absolute/path/wrong.jl (check.jl is beside this file; it only differs from tr/check.jl in how it finds the files and in its sizes).
module LoopSet
v(n) = [Float64(mod(7i, 11)) + 1 for i in 1:n]; z(n) = zeros(n); w(n) = [Float64(mod(5i, 7)) + 0.5 for i in 1:n]
module F1Flag       # 0. a flag is read from the lowest bit of another number
f(v, k, b) = (s = 0.0; for i in 1:length(v); s += v[i] * k; b && (s += 1); end; s)
args(n) = (Main.LoopSet.v(n), 1, false)
end
module T1Sum        # A. counted twice: a sum beside an inner loop that stores
f(A, v) = (s = 0.0; for j in axes(A, 2); for i in axes(A, 1); A[i, j] *= v[j]; end; s += v[j]; end; s)
args(n) = (ones(3, n), [1.0 + i for i in 1:n])
end
module T2Horner     # A.
f(A) = (s = 0; for j in axes(A, 2); for i in axes(A, 1); A[i, j] = 0; end; s = 2s + 1; end; s)
args(n) = (ones(3, n),)
end
module J1TwoStores  # B. a store isn't seen by a later turn
f(r, k) = (for i in eachindex(r); r[i] += 1; r[k] = 5; end; r)
args(n) = (collect(1:n), 1 + n ÷ 2)
end
module J2Neighbour  # B.
f(r, a) = (for i in 2:length(r); r[i-1] += r[i]; r[i] = a[i]; end; r)
args(n) = (Main.LoopSet.v(n), Main.LoopSet.w(n))
end
module J3Last       # B.
f(r, n) = (for i in 2:n; r[i-1] += r[n]; r[i] += 1; end; r)
args(n) = (Main.LoopSet.v(n), n)
end
module J4Swap       # B. plain exchange of places 3 apart
f(h) = (for i in 1:length(h)-3; h[i], h[i+3] = h[i+3], h[i]; end; h)
args(n) = (collect(1:n),)
end
module J5Sum        # B. with one store only
f(r) = (s = 1.0; for i in 3:length(r); s += r[i-2] + r[i]; r[i] = 0.0; end; s)
args(n) = (Main.LoopSet.v(n),)
end
module L3Return     # D. the value returned is that of the turn before
f(r, c) = (s = 1.0; for i in eachindex(r, c); if c[i] > 1; s = r[min(i, length(r))]; else; r[i] = s; end; s > 5.5 && return s; end; s)
args(n) = ([1.0 + 5 * (i > n / 2) + i / n for i in 1:n], [mod(i, 3) for i in 1:n])
end
module K2AnError    # G. "an error" is thrown as if it were the type
f(a) = (s = 0; k = 1; for i in eachindex(a); if a[i] > 5; s = div(k, s); end; end; s)
args(n) = (zeros(n),); bad(n) = (a = zeros(n); a[cld(3n, 4)] = 9.0; (a,))
end
module N1Min        # M. the sign of a NaN
f(r, a, b) = (for i in eachindex(r, a, b); r[i] = min(a[i], b[i]); end; r)
args(n) = (zeros(n), fill(-1.5, n), fill(NaN, n))
end
module D1Lost       # C. the last turn's store is lost
f(a) = (n = length(a); i = 1; while i <= n; a[i] = a[i] / a[n]; i += 1; end; a)
args(n) = (Main.LoopSet.v(n) .+ 1,)
end
module L1Prefix     # D. a sum goes on after the turn that leaves
f(q, lim) = (s = 0; for i in 2:length(q); s += i; q[i] = q[i-1] + s; q[i] > lim && break; end; s)
args(n) = (zeros(Int, n), 5n)
end
module L2Late       # D. a carried value is one turn old
f(r, o) = (s = 0; for i in 2:length(r); s = 1 - s; if r[max(i, 1)] != 0; o[i] && break; r[i] = 0; end; end; s)
args(n) = (ones(n), [i > n / 2 for i in 1:n])
end
module G1Ghost      # E. an inner loop stores although its turn has left or failed
f(A, v) = (for i in axes(A, 1); x = sqrt(v[i]); for j in axes(A, 2); A[i, j] = x; end; end; A)
args(n) = (ones(n, 2), Main.LoopSet.v(n)); bad(n) = (a = args(n); a[2][cld(3n, 4)] = -1.0; a)
end
module G2Ghost      # E. without an error
f(r, c, k) = (for i in 1:1; j1 = 0; while j1 < c[i]; j1 += 1; j2 = 0; while j2 < 5 && k == 0; j2 += 1; r[i] = 9; end; end; end; r)
args(n) = (ones(Int, n), zeros(Int, n), 0)
end
module E1LostStore  # F. a store before an error in an inner loop is lost
f(w, r, k) = (for i in eachindex(w); for j in 1:k; w[i] = 0; r[i-1]; end; end)
args(n) = (ones(Int, n), ones(Int, n), 2)
end
module K1Kind       # G. the wrong error: the text of the message reads an array
@noinline tell(v, i) = throw(ArgumentError(string("bad value ", v[i])))
f(r, a) = (for i in eachindex(r, a); a[i] < 0 && tell(a, i); r[i] = a[i]; end; r)
args(n) = (zeros(n), Main.LoopSet.v(n)); bad(n) = (a = args(n); a[2][cld(3n, 4)] = -1.0; a)
end
module U1Unset      # H. a variable that isn't set
f(r, a) = (for i in eachindex(r, a); if a[i] > 0; y = a[i] * 2; end; r[i] = y; end; r)
args(n) = (zeros(n), Main.LoopSet.v(n)); bad(n) = (a = args(n); a[2][cld(3n, 4)] = -1.0; a)
end
module C1Tables     # I. two constant tables that are `isequal`
const A = (1, 2, 3, 4, 5, 6, 7, 8, 9); const B = (1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0)
f(r, a) = (for i in eachindex(r, a); r[i] = B[a[i]] * A[a[i]]; end; r)
args(n) = (zeros(n), [1 + mod(i, 9) for i in 1:n])
end
module C2Alias      # J. a constant vector that is also the array that is written
const T = collect(1.0:5000.0)
f(r, n) = (for i in 2:n; r[i] = T[i-1] * 0.5 + 1.0; end; r)
args(n) = (copyto!(T, 1.0:5000.0); (T, n))
end
module C3Grows      # J. a constant vector that grows after the translation
const T = [1.0]
f(r) = (for i in eachindex(r); r[i] = T[i] + length(T); end; r)
args(n) = (resize!(T, n); T .= 1:n; (zeros(n),))
end
module M1Muladd     # K. when LLVM fuses `muladd`
f(r, a) = (for i in eachindex(r, a); r[i] = muladd(a[i], a[i], -a[i] * a[i]); end; r)
args(n) = (zeros(n), Main.LoopSet.v(n) ./ 3)
end
module M2Muladd     # K. two muladds of one product
f(r, a, b) = (for i in eachindex(r, a, b); r[i] = muladd(a[i], b[i], 0.1) / muladd(a[i], b[i], 0.7); end; r)
args(n) = (zeros(n), [1 + sin(i) / 7 for i in 1:n], [1 + cos(i) / 7 for i in 1:n])
end
module S1Simd       # L. `@simd` sums
f(a) = (s = 0.0; @inbounds @simd for i in eachindex(a); s += a[i]; end; s)
args(n) = ([1 / i + sin(i) for i in 1:n],)
end
module X1Crash      # translator: KeyError "v_ne"
const A = (true, false, true, true, false, true, false, true, true, false); const B = (1, 0, 1, 1, 0, 1, 0, 1, 1, 0)
f(r, a) = (for i in eachindex(r, a); r[i] = (A[a[i]] ? 10 : 20) + B[a[i]]; end; r)
args(n) = (zeros(Int, n), [1 + mod(i, 10) for i in 1:n])
end
module X2Crash      # translator: BoundsError in `analyze`
f(r, a) = try; for i in eachindex(r, a); r[i] = sqrt(a[i]); end; 0; catch e; e isa DomainError ? 1 : 2; end
args(n) = (zeros(n), Main.LoopSet.v(n))
end
const ENTRIES = [F1Flag, T1Sum, T2Horner, J1TwoStores, J2Neighbour, J3Last, J4Swap, J5Sum, D1Lost, L1Prefix, L2Late, L3Return, G1Ghost, G2Ghost, E1LostStore, K1Kind, K2AnError, U1Unset, C1Tables, C2Alias, C3Grows, M1Muladd, M2Muladd, S1Simd, N1Min, X1Crash, X2Crash]
end
