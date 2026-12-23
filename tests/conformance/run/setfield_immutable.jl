# Setting an immutable struct's field: Julia's setfield! error (#740).
struct P
    x
end
p = P(1)
p.x = 2
