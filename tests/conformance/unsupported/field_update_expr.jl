# Updating the field of an object that isn't a name (#740, left to #836): Julia reads `ms[1]` once, which isn't
# modelled yet.
# Lifted by: #836
mutable struct M
    x
end
ms = (M(1), M(2))
ms[1].x += 1
println(ms)
