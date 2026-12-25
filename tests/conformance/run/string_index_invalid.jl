# An index inside a character: Julia's `StringIndexError`, with the valid index before it (#1581).
println(1)
println("é"[2])
