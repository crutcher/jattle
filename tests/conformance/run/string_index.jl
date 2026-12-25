# Indexing a string is by byte, giving a `Char` (#744), with `thisind` and `nextind` as Julia's.
s = "aé€\U1f600\xff\xc0\x80\xe0\x80z"
println("abc"[2], " ", repr(s[2]), " ", repr(s[4]), " ", repr(s[7]), " ", repr(s[11]), " ", repr(s[12]), " ", repr(s[14]))
println(s[end], " ", lastindex(s), " ", firstindex(s), " ", lastindex(""), " ", ncodeunits(s))
for i in 0:ncodeunits(s) + 1
    print(thisind(s, i), " ")
end
println()
for i in 0:ncodeunits(s)
    print(nextind(s, i), " ")
end
println()
for c in s
    print(repr(c), " ")
end
println()
println(iterate(s), " ", iterate(s, 3), " ", iterate(s, 16), " ", iterate("", 1))
for c in ""; println(c); end
println("done")
