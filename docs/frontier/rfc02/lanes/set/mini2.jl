# More small loops for the translator's own test: inner loops that are written out.
module LoopSet
using_xs(n) = [0.001 + 7.77 * mod(i * 0.6180339887498949, 1.0) for i in 1:n]
module Shift       # an inner loop that stores and loads one small array
f(a, w) = (for i in 1:4:length(a)-3; for t in 5:8; w[t] = w[t-1] ⊻ w[t-4]; end; for t in 1:4; w[t] = a[i+t-1] + w[t+4]; end; a[i] = w[1]; end; nothing)
args(n) = (collect(UInt32, 1:4n), zeros(UInt32, 8))
end
module Rot         # five values handed round
f(a) = (x = UInt32(1); y = UInt32(2); z = UInt32(3); for i in eachindex(a); for t in 1:3; tmp = (x << 5 | x >> 27) + a[i] + z; z = y; y = x; x = tmp; end; end; (x, y, z))
args(n) = (collect(UInt32, 1:n),)
end
module Acc         # the state is stored, then read again
f(a, h) = (for i in eachindex(a); x = h[1]; y = h[2]; for t in 1:3; tmp = x + a[i]; x = y; y = tmp; end; h[1] += x; h[2] += y; end; h)
args(n) = (collect(UInt32, 1:n), UInt32[5, 7])
end
const ENTRIES = [Shift, Rot, Acc]
end
