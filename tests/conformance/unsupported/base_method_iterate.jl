# A program's own iterator (#2064): `Base.iterate` with a default state, and `Base.length`, both found by
# `for` and by a call through the function.
# Lifted by: #2064
struct Count
    n::Int
end
Base.iterate(c::Count, s = 1) = s > c.n ? nothing : (s * 10, s + 1)
Base.length(c::Count) = c.n
for x in Count(3)
    println(x)
end
println(length(Count(4)))
println(iterate(Count(2), 2))
println(iterate(Count(2), 3))
println(Base.iterate((7, 8)))
