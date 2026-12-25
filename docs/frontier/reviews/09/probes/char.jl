# Claim 1: Char is UTF-8 bytes left-aligned in 32 bits, invalid sequences included.
s = "a\xff\xc0\x80b"
println(collect(s)); println(length(s), " ", ncodeunits(s), " ", isvalid(s))
println(reinterpret(UInt32, "a\xff"[2]) == 0xff000000)
# Two invalid characters that utf8::Decoded gives the same (width 2, valid false, point 0):
c1 = "\xc0\x80"[1]; c2 = "\xe0\x80"[1]
println(length("\xc0\x80"), " ", length("\xe0\x80"), " ", c1 == c2, " ", repr(c1), " ", repr(c2), " ",
        repr(reinterpret(UInt32, c1)), " ", repr(reinterpret(UInt32, c2)))
println(repr("a\xff\xc0\x80b"), " ", repr("\xe0\x80"))
println(uppercase("straße"))
println(isless('\xff', 'a'), " ", '\xc0\x80' < '\xe0\x80', " ", codepoint('a'))
try; codepoint('\xff'); catch e; println(sprint(showerror, e)); end
