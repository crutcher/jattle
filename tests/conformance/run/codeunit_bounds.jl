# `codeunit(s, i)` past the string's end (#1582): `BoundsError`, as indexing gives.
println(codeunit("abc", 3))
println(codeunit("abc", 4))
