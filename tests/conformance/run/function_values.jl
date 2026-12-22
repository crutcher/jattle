# Base's functions as values (#667): aliases share one, printed as Julia names it.
g = +
println(g)
println(÷)
println((÷) === div, (+) === (-), (≤) === (<=))
println(≤, ⊻, %, ≢)
t = (println, tuple, ===, length)
println(t)
println(t === (println, tuple, ===, length))
f2(x::Int) = 1
f2(+)
