function collatz(n)
    steps = 0
    while n != 1
        n = n % 2 == 0 ? n ÷ 2 : 3n + 1
        steps += 1
    end
    steps
end
function total(n)
    t = 0
    for i in 1:n
        t += collatz(i)
    end
    t
end
println(total(10000))
