# `textwidth` of a `Char` and of a string (#1757): ASCII's fast path, controls, a combining mark, U+2028,
# wide characters, a surrogate, a malformed and an overlong `Char`, and a string as the sum of its characters.
for c in ('a', '\t', '\x7f', 'é', '\u0301', '\u2028', '中', '\U1F600', '\ud800', "\xff"[1], "\xc0\x80"[1])
    println(repr(c), " ", textwidth(c))
end
println(textwidth("March"), " ", textwidth("é中😀"), " ", textwidth("\xc0\x80x"), " ", textwidth(""))
s = "a中b"
println(textwidth(SubString(s, 2, 5)), " ", textwidth(SubString(s, 5)))
