module LoopSet
module E1Endless
rec(y::Float64, m::Int) = (m <= 0 && return (y + y); y <= y && return -2.0; y > 0.3 ? 0.5 * rec((y - y), m - 1) : rec((-2.0 * -2.0), m - 1) + y)
f(a, c, r) = (t = 1.0; for i in eachindex(a); r[i] = t; t = rec(a[i] + a[i], mod(i, 5)); end; t)
args(n) = ([0.1i for i in 1:n], [1 for i in 1:n], zeros(n))
end
const ENTRIES = [E1Endless]
end
