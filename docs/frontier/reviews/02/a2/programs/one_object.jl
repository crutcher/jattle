# As million.jl, with one object that is set a million times.
mutable struct M
    x
end
function some(m, n)
    i = 0
    while i < n
        m.x = i
        i = i + 1
    end
    n
end
function main(n)
    m = M(0)
    k = 0
    t = 0
    while k < n
        t = t + some(m, 1000)
        k = k + 1
    end
    t + m.x
end
println(main(1000))
