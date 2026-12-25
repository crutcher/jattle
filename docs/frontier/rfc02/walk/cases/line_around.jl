g(n) = n
function f()
    y = let z = 5
        z + 1
    end
    g(let w = 5
        w + 1
    end)
    println(y)
end
f()
