# A program's own iterator (#2064): `Base.iterate` with a default state and `Base.length`, found by `for`
# and by calls through Base's function, splatted ones too; on a type under the program's own abstract type,
# and on a mutable struct; a tuple's iteration still Base's.
abstract type Seq end
struct Count <: Seq
    n::Int
end
Base.iterate(c::Count, s = 1) = s > c.n ? nothing : (s * 10, s + 1)
Base.length(c::Count) = c.n
for x in Count(3)
    println(x)
end
println(length(Count(4)))
args = (Count(5),)
println(length(args...))
println(iterate(Count(2), 2))
println(iterate(Count(2), 3))
println(Base.iterate((7, 8)))
mutable struct Down
    k::Int
end
function Base.iterate(d::Down, s::Int)
    s == 0 ? nothing : (s, s - 1)
end
Base.iterate(d::Down) = iterate(d, d.k)
t = 0
for x in Down(4)
    global t += x
end
println(t)
println(length((1, 2, 3)))
