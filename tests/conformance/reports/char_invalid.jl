# A malformed character's code point (#1643): Julia's InvalidCharError, its default show.
c = '\xff'
println(c == '\xff')
println(Int(c))
