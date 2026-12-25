# `isequal` of a string or a character is `===` (#744).
println(isequal("a", "a"), " ", isequal("a", 'a'), " ", isequal("a", 1), " ", isequal('a', 'a'), " ", isequal('a', 'b'))
println(isequal("", ""), " ", isequal("é", "e"), " ", isequal(nothing, "a"), " ", isequal(("a",), "a"))
