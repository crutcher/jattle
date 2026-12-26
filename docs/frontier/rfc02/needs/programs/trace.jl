leaf() = throw(17)
four() = leaf()
three() = four()
two() = three()
one() = two()

function t003()
    try
        one()
    catch e
        return e + 1
    end
    return 0
end
