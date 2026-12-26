# A program's own indexing (#2064): `Base.getindex`, `Base.firstindex` and `Base.lastindex` on its type,
# found by `d[i]`, `d[end]`, `d[begin]` and a call through Base's function; another receiver's indexing
# still Base's.
struct D
    xs::Tuple{Int,Int,Int}
end
Base.getindex(d::D, i::Int) = d.xs[i] * 2
Base.lastindex(d::D) = 3
function Base.firstindex(d::D)
    1
end
d = D((1, 2, 3))
println(d[2])
println(d[end])
println(d[begin])
println(getindex(d, 1))
println(Base.getindex(d, 3))
println((4, 5, 6)[end])
println(lastindex((4, 5)))
g = getindex
println(g(d, 2))
