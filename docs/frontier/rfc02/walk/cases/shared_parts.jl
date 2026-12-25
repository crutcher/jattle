mutable struct M
    t
end
m = M(0)
x = (m, m)
for i in 1:6
    global x = (x, x)
end
m.t = x
println(1)
