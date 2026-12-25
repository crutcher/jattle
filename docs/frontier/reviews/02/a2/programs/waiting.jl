# 90,000 callers waiting, and the innermost makes a million objects, in 1,000 calls.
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
down(k) = k == 0 ? main(1000) : 1 + down(k - 1)
println(down(90000))
