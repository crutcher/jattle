a = gensym()
b = gensym(:x)
h(x) = y -> y + x
println(a, " ", b, " ", a)
println(repr(b), " ", typeof(y -> y), " ", nameof(typeof(h(1))))
