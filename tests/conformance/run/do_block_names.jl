# A `do` block's closure is named in conversion order with the program's other closures (#1660), and
# prints as they do.
id(g, a) = g
k = x -> x
r = id(1) do y
    y + 1
end
s = id(2) do y
    (z -> z)(y)
end
m = x -> x
println(r)
println(typeof(k), " ", typeof(r), " ", typeof(s), " ", typeof(m))
println((r, 1))
