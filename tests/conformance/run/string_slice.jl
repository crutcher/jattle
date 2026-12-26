# `s[a:z]` of a string (#2120): through the end of `z`'s character, "" for an empty range; `reverse` by
# characters, a bad byte kept whole; `Symbol(s)`. Then a range that starts inside a character.
s = "aé€z"
println(s[2:4], " ", repr(s[9:8]), " ", s[1:1], " ", s[4:4])
println(reverse(s), " ", repr(reverse("a\xc3")), " ", repr(Symbol("ab")), " ", Symbol("x") === :x)
r = 3:4
println(s[r])
