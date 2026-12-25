# `Char(n)` past UInt32 (#1643): InexactError: trunc(UInt32, n).
println(Char(2^32))
