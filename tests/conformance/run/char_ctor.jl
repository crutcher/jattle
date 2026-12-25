# `Char(n)`: the character at code point `n`, past U+10FFFF and at a surrogate too (#1582).
println(Char(97), Char(233), Char(8364), " ", typeof(Char(65)))
println(repr(Char(1114112)), " ", repr(Char(55296)), " ", repr(Char(0)), " ", repr(Char(true)), " ", Char('x'))
f = Char
println(f(98), Char(Int('a') + 2))
