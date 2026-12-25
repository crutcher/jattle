# A `Char` plus or minus an integer is a `Char`, and one `Char` minus another an `Int` (#1582).
println('a' + 1)
println(1 + 'a', 'b' - 1, 'a' + true, true + 'a', 'z' - 'a', 'a' - 'z')
println(repr('a' + 31), " ", repr(' ' + 95), " ", repr('\0' - 0))
println('é' + 1, 'é' - 233 + 65, '€' - 'é', " ", repr('\U10ffff' + 1), " ", repr('\ud7ff' + 1), " ", repr('😀' - 128512))
