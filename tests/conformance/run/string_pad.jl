# lpad and rpad (#2120): padded by textwidth, so a wide character counts two columns, and a
# wide pad that doesn't fit whole is cut after the character that reaches the width.
println(lpad("7", 3), "|", rpad("ab", 4), "|", lpad("abc", 2))
println(lpad("a", 4, "漢"), "|", rpad("a", 4, "xy"), "|", rpad("ab", 5, "漢x"))
println(lpad('é', 3, '.'), "|", rpad("漢", 5, '-'), "|", lpad("a", 6, "x漢"))
println(repr(lpad("", 2, "ab")), " ", length(rpad("é", 10)))
