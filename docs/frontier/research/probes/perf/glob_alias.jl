function inner(i, m)
    s = 0
    j = 0
    while L(j, m)
        j = P(j, 1)
        s = P(s, R(T(i, j), 7))
    end
    s
end
P = +
T = *
L = <
R = %
function main()
    a = 0
    for i in 1:400
        a += inner(i, 1000)
    end
    a
end
println(main())
