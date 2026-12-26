# Methods of Base's functions that #2064 doesn't open: one on a type Base has methods for (`Int`), which
# would change Base's own answers, and one of a function past `iterate`, `getindex`, `length`,
# `firstindex` and `lastindex`.
# Lifted by: #2082
struct P
    x::Int
end
Base.length(x::Int) = 5
println(length(1))
Base.isempty(p::P) = p.x == 0
println(isempty(P(0)))
