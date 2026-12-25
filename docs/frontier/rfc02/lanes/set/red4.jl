# Recursions in frames that the random tests broke.
module LoopSet
module F1Side              # the second call only on one side of a condition, one call in the loop
g(y::Float64, m::Int) = (m <= 0 && return y + 1.0; z = g(y * 0.5, m - 1); y <= 0.5 ? z : g(y - 0.25, m - 1) - z)
f(a, r) = (for i in eachindex(a); r[i] = g(a[i], 4); end; 0)
args(n) = ([mod(7i, 23) / 10 for i in 1:n], zeros(n))
end
module F2Twice             # the same recursion called twice in a turn
g(y::Float64, m::Int) = (m <= 0 && return y + 1.0; z = g(y * 0.5, m - 1); w = g(y - 0.25, m - 1); w - z * 0.5)
f(a, r) = (s = 0.0; for i in eachindex(a); s += g(a[i], 4); r[i] = g(1.25, mod(i, 5)); end; s)
args(n) = ([mod(7i, 23) / 10 for i in 1:n], zeros(n))
end
module F3Both
import ..F1Side: g
f(a, r) = (s = 0.0; for i in eachindex(a); s += g(a[i], 4); r[i] = g(1.25, mod(i, 5)); end; s)
args(n) = ([mod(7i, 23) / 10 for i in 1:n], zeros(n))
end
module F4Math              # the same with calls of Base in the frame
g(y::Float64, m::Int) = (m <= 0 && return cbrt(y); z = g(y * 0.5, m - 1); y <= 0.5 ? z : g(cbrt(y), m - 1) - z)
f(a, r) = (for i in eachindex(a); r[i] = g(a[i], 4); end; 0)
args(n) = ([mod(7i, 23) / 10 for i in 1:n], zeros(n))
end
const ENTRIES = [F1Side, F2Twice, F3Both, F4Math]
end
