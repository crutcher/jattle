# A mutable struct's fields read and set in a loop: 50,000 turns.
mutable struct Point
    x::Int
    y::Int
end
function walk(p, n)
    i = 0
    while i < n
        i += 1
        p.x = p.x + i
        p.y = p.y + p.x % 3
    end
    p.x + p.y
end
# Five calls, since one run of a body has fuel for 1,000,000 steps in verne, short of 50,000 turns.
function total(p)
    for k in 1:5
        walk(p, 10000)
    end
    p.x + p.y
end
println(total(Point(0, 0)))
