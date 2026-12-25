# 1,000 calls that each make 1,000 objects and drop them.
mutable struct M
    x
end
function some(n)
    i = 0
    while i < n
        M(i)
        i = i + 1
    end
    n
end
function main(n)
    k = 0
    t = 0
    while k < n
        t = t + some(1000)
        k = k + 1
    end
    t
end
println(main(1000))
