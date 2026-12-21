# `end` and `begin` in an index (#417): `lastindex` and `firstindex` of the indexed value.
t = (10, 20, 30)
println(t[end])
println(t[begin])
println(t[end - 1] + t[begin + 1])
r = 4:9
println(r[end])
println(r[end, 1])
u = (1, 2)
println(t[u[end]])
nested = ((1, 2), (3, 4, 5))
println(nested[end][end])
println(nested[begin][end])
for i in 0:2
    print(t[end - i])
end
println()
println(5[end])
t[end, end]
