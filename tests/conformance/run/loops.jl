# `for` over ranges, tuples and a number; nested, and with two specs.
s = 0
for i in 1:10
    global s += i
end
println(s)
for x in (1, 2.5, nothing, true)
    println(x)
end
for x in 42
    println(x)
end
for i in 3:1
    println(i)
end
for i in 1:3
    for j in i:3
        print(i * 10 + j)
    end
end
println()
# Two specs: `continue` goes on with the latest, `break` leaves the whole loop.
for i in 1:3, j in 1:3
    j == 2 && continue
    i == 3 && break
    print(i, j)
end
println()
# The loop variable is each iteration's own.
for i in 1:3
    print(i)
    i = 100
end
println()
