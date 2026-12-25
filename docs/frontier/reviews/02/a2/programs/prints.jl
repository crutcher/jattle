# Streaming: a line of output after each 100 objects, a million objects in all.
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
    while k < n
        some(100)
        k = k + 1
        println(k)
    end
end
main(10000)
