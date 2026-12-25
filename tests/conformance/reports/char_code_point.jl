# `Char(n)` from 0x200000 (#1643): Julia's CodePointError, the UInt32 in eight hex digits.
println(repr(Char(2^21 - 1)))
println(Char(2^21))
