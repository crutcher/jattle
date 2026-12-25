# `prevind` and `isvalid(s, i)` over a string of one-, two- and three-byte characters (#2120), and
# `prevind` two past the end: `BoundsError`.
s = "aé€z"
println(prevind(s, 4), " ", prevind(s, 8), " ", prevind(s, 1))
println(isvalid(s, 2), " ", isvalid(s, 3), " ", isvalid(s, 8))
function backwards(s)
    i = lastindex(s)
    while i > 0
        print(s[i])
        i = prevind(s, i)
    end
    println()
end
backwards(s)
println(prevind(s, 9))
