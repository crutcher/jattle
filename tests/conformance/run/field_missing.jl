# A field a struct has not: FieldError, with the fields it has (#740).
struct P
    x
    y
end
p = P(1, 2)
println(p.x)
p.z
