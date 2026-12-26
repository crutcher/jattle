function descend(n)
    if n > 0
        return descend(n - 1) + 1
    end
    return 0
end
t001() = descend(3)
