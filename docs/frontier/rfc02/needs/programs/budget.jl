function inner(n)
    x = 0
    while n > 0
        x = x + n
        n = n - 1
    end
    return x
end

function t002()
    n = 4
    total = 0
    while n > 0
        total = total + inner(n)
        n = n - 1
    end
    return total
end
