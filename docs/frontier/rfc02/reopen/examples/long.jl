function drain(n)
    while n > 0
        n -= 1
    end
    throw(n)
end

drain(600000)
