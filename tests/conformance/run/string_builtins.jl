# `string` and `repr` (#744): what `print` and `show` write, as a String.
println(string())
println(string(1, "a", 'b', (1, 'c'), 2.0, true, nothing, :s))
println(repr("a\$\n"), " ", repr('\''), " ", repr(1), " ", repr((1, "x")), " ", repr(:y), " ", repr(nothing), " ", repr(Int64))
println(typeof(string()), " ", typeof(repr(1)), " ", typeof(string("a")))
println(repr(repr("q")))
println(string("a") === "a", " ", repr('a') == "'a'")
struct Q; a; end
println(string(Q("w")), " ", repr(Q('c')))
println(string(+), " ", repr(-), " ", string(Int64))
