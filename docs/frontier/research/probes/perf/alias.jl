function inner(i, m, p, t, l, r)
    s = 0
    j = 0
    while l(j, m)
        j = p(j, 1)
        s = p(s, r(t(i, j), 7))
    end
    s
end
function outer(n, m, p, t, l, r)
    a = 0
    for i in 1:n
        a += inner(i, m, p, t, l, r)
    end
    a
end
println(outer(400, 1000, +, *, <, %))
