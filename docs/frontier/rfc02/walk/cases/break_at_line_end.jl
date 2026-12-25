mutable struct P
    x
end
p = P(0)
function f()
    for i in 1:3
        t = i * 2
    end
end
f()
p.x = 3
