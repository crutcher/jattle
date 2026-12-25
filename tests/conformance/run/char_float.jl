# `Char(x)` of a whole float is the character at that code point; -0.0 is NUL (#1643).
println(Char(98.0), Char(233.0), " ", repr(Char(-0.0)), " ", repr(Char(1.114112e6)))
