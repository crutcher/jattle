# A pause at each event: 100 calls that each run println 1,000 times.
function say(n)
    i = 0
    while i < n
        println(i)
        i = i + 1
    end
    0
end
function main(n)
    k = 0
    while k < n
        say(1000)
        k = k + 1
    end
    0
end
main(100)
