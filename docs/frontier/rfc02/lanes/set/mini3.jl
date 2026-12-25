# Small recursions, for the rule for frames: what may share a frame, what waits, what is refused, and errors in the middle. And three errors after a store.
# Not part of the 30. For Endless, Writes, Before and Tell, giving up is a right answer and another result than Julia's is not.
module LoopSet
module Fib         # two calls that don't need each other
fib(n) = n < 2 ? n : fib(n - 1) + fib(n - 2)
f(r, a) = (for i in eachindex(r, a); r[i] = fib(a[i]); end; r)
args(n) = (zeros(Int, n), [mod(7i, 12) for i in 1:n])
end
module Ack         # a call whose argument is the answer of another
ack(m, n) = m == 0 ? n + 1 : n == 0 ? ack(m - 1, 1) : ack(m - 1, ack(m, n - 1))
f(r, a) = (for i in eachindex(r, a); r[i] = ack(mod(a[i], 3), mod(a[i], 5)); end; r)
args(n) = (zeros(Int, n), collect(1:n))
end
module Tree        # calls that read arrays, one or both sides empty
walk(l, r, v, i) = i == 0 ? 0.0 : v[i] - 2.0 * walk(l, r, v, l[i]) / (1.0 + walk(l, r, v, r[i])^2)
f(o, l, r, v) = (for i in eachindex(o); o[i] = walk(l, r, v, i); end; o)
args(n) = (zeros(n), [mod(3i, 4) == 0 || 2i > n ? 0 : 2i for i in 1:n], [mod(i, 5) == 0 || 2i + 1 > n ? 0 : 2i + 1 for i in 1:n], [flt(i) for i in 1:n])
flt(i) = 0.01 + mod(i * 0.6180339887498949, 1.0)
bad(n) = (a = args(n); a[2][cld(2n, 3)] = n + 5; a)          # an index outside, in the middle of a tree
end
module Late        # the answer of the first call decides whether the second is made
g(n) = n <= 1 ? 1 : (x = g(n - 1); isodd(x) ? x + g(n - 2) : x + 1)
f(r, a) = (for i in eachindex(r, a); r[i] = g(a[i]); end; r)
args(n) = (zeros(Int, n), [mod(5i, 13) for i in 1:n])
end
module Throws      # an error deep in the calls of some turns, stores before it stay
g(n, k) = n == 0 ? sqrt(Float64(k)) : g(n - 1, k) + g(n - 1, k - 1)
f(r, a) = (for i in eachindex(r, a); r[i] = g(3, a[i]); end; r)
args(n) = (zeros(n), [3 + mod(i, 9) for i in 1:n])
bad(n) = (a = args(n); a[2][cld(3n, 4)] = 1; a)
end
module Endless     # the first call throws and the second alone never ends (400 deep is as far as the engine goes)
g(n, k) = k == 0 ? sqrt(Float64(n)) : k < 0 ? g(n, k - 1) + 1.0 : g(n, k - 1) + (n < 0 ? g(n, -1) : 1.0)
f(r, a) = (for i in eachindex(r, a); r[i] = g(a[i], 2); end; r)
args(n) = (zeros(n), [mod(i, 9) for i in 1:n])
bad(n) = (a = args(n); a[2][cld(3n, 4)] = -1; a)
end
module Writes      # the callee stores: refused
g(m, n) = (m[1] += n; n < 2 ? m[1] : g(m, n - 1) + g(m, n - 2))
f(r, m) = (for i in eachindex(r); r[i] = g(m, mod(i, 6)); end; r)
args(n) = (zeros(Int, n), [0])
end
module Mixed       # two sorts of error: the engine doesn't know which is first
g(v, n, k) = n == 0 ? (k < 0 ? sqrt(Float64(k)) : v[k]) : g(v, n - 1, k) + g(v, n - 1, k - 1)
f(r, v, a) = (for i in eachindex(r, a); r[i] = g(v, 2, a[i]); end; r)
args(n) = (zeros(n), collect(1.0:20.0), [3 + mod(i, 9) for i in 1:n])
bad(n) = (a = args(n); a[3][cld(3n, 4)] = 1; a)
end
module Before      # a store on the way to an error must be seen
f(r, a) = (for i in eachindex(r, a); a[i] < 0 && (r[1] = -7.0; throw(ArgumentError("negative"))); r[i] = sqrt(a[i]); end; r)
args(n) = (zeros(n), [1.0 + mod(i, 9) for i in 1:n])
bad(n) = (a = args(n); a[2][cld(3n, 4)] = -1.0; a)
end
module Tell        # the same, in a function that never returns
@noinline tell(r, i) = (r[1] = i; error("turn $i"))
f(r, a) = (for i in eachindex(r, a); a[i] < 0 && tell(r, i); r[i] = sqrt(a[i]); end; r)
args(n) = (zeros(n), [1.0 + mod(i, 9) for i in 1:n])
bad(n) = (a = args(n); a[2][cld(3n, 4)] = -1.0; a)
end
module Text        # an error with a text made on the spot
f(r, a) = (for i in eachindex(r, a); a[i] < 0 && error("turn $i has $(a[i])"); r[i] = sqrt(a[i]); end; r)
args(n) = (zeros(n), [1.0 + mod(i, 9) for i in 1:n])
bad(n) = (a = args(n); a[2][cld(3n, 4)] = -1.0; a)
end
const ENTRIES = [Fib, Ack, Tree, Late, Throws, Endless, Writes, Mixed, Before, Tell, Text]
end
