# `Int`, `Int64` and `Float64` of a `Char`: its code point, past U+10FFFF too (#1582).
println(Int('a'), " ", Int64('é'), " ", Int('😀'), " ", Float64('€'), " ", Int('\U10ffff' + 1), " ", Int('\ud800'))
x = 'q'
println(typeof(Int(x)), " ", Int(x - 1))
