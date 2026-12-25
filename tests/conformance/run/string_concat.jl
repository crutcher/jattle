# `*` of strings and characters is their `string`, a String (#744).
println("a")
println("a" * "b")
println('a' * 'b', " ", "x" * 'y' * "z", " ", *("one"), " ", *('q'))
println(typeof('a' * 'b'), " ", typeof(*('q')))
println(repr("é" * "\xff" * '\0'))
println(("a" * "b") == "ab", " ", ("a" * "b") === "ab")
