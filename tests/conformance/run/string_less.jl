# Strings are ordered by their bytes, unsigned, the shorter first; characters by their words (#744).
println("a" < "b", " ", "ab" < "a", " ", "" < "a", " ", "\xff" < "a", " ", "é" < "z", " ", "a" < "a")
println("b" >= "a", " ", "a" <= "a", " ", "b" > "ab", " ", "ab" >= "abc", " ", isless("a", "b"), " ", isless("b", "a"))
println('a' < 'b', " ", '\xff' < 'a', " ", 'é' > 'z', " ", isless('b', 'a'), " ", 'a' <= 'a', " ", 'b' >= 'c')
println("a" < "b" < "c", " ", 'a' < 'b' <= 'b')
