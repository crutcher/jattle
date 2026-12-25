# Plain statements: 500 calls of a loop of 20,000 additions.
function sum_to(n)
    i = 0
    s = 0
    while i < n
        s = s + i
        i = i + 1
    end
    s
end
function main(n)
    k = 0
    t = 0
    while k < n
        t = t + sum_to(20000)
        k = k + 1
    end
    t
end
println(main(500))
