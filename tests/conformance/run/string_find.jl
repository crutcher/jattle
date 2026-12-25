# `findfirst` and `findnext` of strings and characters (#2120): a string's match is a range, a character's
# an index; `nothing` when there is none, printed by `repr`. A one-character needle is looked for as a
# character, so the start of "€" alone isn't found inside it. Then `findnext` inside a character.
s = "aé€z"
println(findfirst("é€", s), " ", findfirst("", s), " ", repr(findfirst("\xe2\x82", s)), " ", findfirst('€', s))
println(findnext('a', "aba", 2), " ", repr(findnext('a', "aba", 4)), " ", findnext("ab", "abab", 2))
function all_a(t)
    i = findfirst('a', t)
    while i !== nothing
        print(i, " ")
        i = findnext('a', t, i + 1)
    end
    println()
end
all_a("banana")
println(findnext('a', s, 3))
