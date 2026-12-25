# Loops that the random tests broke after the reviewer's, made smaller: the second round.
module LoopSet
struct P; x::Float64; k::Int32; b::Bool; end
module R1Last              # a last block of one lane: the turn before's counter
f(c, w) = (s1 = 0; n = length(c); for i in 1:n; w[i] = c[mod1(s1, n)]; s1 = i; end; 0)
args(n) = (Int32[mod(7i, 23) for i in 1:n], zeros(Int32, n))
end
module R2Fixed             # a sum of the same number, narrower than the sum
f(k) = (s1 = 1; n = length(k); for i in 1:n; s1 = s1 - k[n]; end; s1)
args(n) = (Int32[i for i in n:-1:1],)
end
module R3Arm               # a floored division on one side of a branch
f(o, q, r) = (for i in eachindex(o); q[i] = o[i] ? max(i - 7, fld(i, 7)) : 0; r[i] = o[i] ? 0.5 : 0.0; end; 0)
args(n) = (Bool[i % 3 == 0 for i in 1:n], zeros(Int, n), zeros(n))
end
module R4Keep              # a value that is kept until a condition holds, taken from the turn before
f(m, h) = (s1 = 1.0f0; s2 = 1.0f0; for i in eachindex(m); s1 = m[i] ? s2 : s1; s2 = h[i]; end; s1)
args(n) = (Bool[i % 3 == 0 for i in 1:n], Float32[i / 4 for i in 1:n])
end
const ENTRIES = [R1Last, R2Fixed, R3Arm, R4Keep]
end
