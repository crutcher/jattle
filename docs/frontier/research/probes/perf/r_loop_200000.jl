function f(n)
    s = 0
    i = 0
    while i < n
        i = i + 1
        s = s + i % 7
    end
    s
end
println(f(200000))
