# A mutable struct with no `iterate` doesn't iterate as a number does (#2057).
mutable struct M
    x::Int
end
m = M(1)
for x in m
    println(x)
end
