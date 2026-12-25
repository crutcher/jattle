# A line, then about 2 s of work: the time to the first byte.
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
    println(:start)
    k = 0
    t = 0
    while k < n
        t = t + sum_to(20000)
        k = k + 1
    end
    println(t)
end
main(18)
