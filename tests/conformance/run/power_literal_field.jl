# A field updated by a literal power (#940): `s.a` becomes 0.5.
mutable struct S
    a
end
s = S(2)
s.a ^= -1
println(s.a)
