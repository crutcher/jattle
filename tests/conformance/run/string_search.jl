# `startswith`, `endswith`, `occursin`, `cmp` and `^` of strings and characters (#2120). A search never
# matches a piece of a character at the edges, and a one-character needle is found by characters.
s = "aé€z"
println(startswith(s, "aé"), " ", startswith(s, "a\xc3"), " ", startswith(s, 'a'), " ", startswith("", 'a'))
println(endswith(s, "€z"), " ", endswith(s, "\xacz"), " ", endswith(s, 'z'))
println(occursin("é€", s), " ", occursin("\xe2\x82", s), " ", occursin('€', s), " ", occursin("", s))
println(cmp("ab", "b"), " ", cmp("b", "b"), " ", cmp('b', 'a'))
n = 3
println("ab"^n, " ", 'é'^n, " ", repr(""^n))
