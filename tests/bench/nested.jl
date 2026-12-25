# Integer arithmetic in a loop, inside a loop of calls: 400,000 turns.
function inner(i, m)
    s = 0
    j = 0
    while j < m
        j = j + 1
        s = s + (i * j) % 7
    end
    s
end
function outer(n, m)
    t = 0
    for i in 1:n
        t += inner(i, m)
    end
    t
end
println(outer(400, 1000))
