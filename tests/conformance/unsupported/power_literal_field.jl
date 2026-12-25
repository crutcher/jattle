# And of a field (#940).
# Lifted by: #940
mutable struct S
    a
end
s = S(2)
s.a ^= -1
println(s.a)
