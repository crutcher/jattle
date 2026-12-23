# A field a mutable struct has not: FieldError (#740).
mutable struct M
    x
end
m = M(1)
m.z = 3
