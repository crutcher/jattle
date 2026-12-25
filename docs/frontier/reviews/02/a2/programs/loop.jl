# No objects: a plain loop, 2 million times round in 20 calls (Verne gives each call a million steps).
function some(n)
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
        t = t + some(100000)
        k = k + 1
    end
    t
end
println(main(20))
