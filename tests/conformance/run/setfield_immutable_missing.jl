# A field an immutable struct has not: FieldError comes first (#740).
struct P
    x
end
p = P(1)
p.z = 1
