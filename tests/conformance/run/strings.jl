# Strings and characters as values (#744): literals, `print`, `println`, and `show` inside a tuple.
println("hi")
print("a", "b", 1, 'c', '\n')
println("tab\there", " é ", 'é', ' ', '∀')
s = "x"
println(s, s)
println(("a", 'b', "c\"d", "\$x", "\\", 'q'))
println(("\n\t\r\e\a\b\f\v", '\0', "\0", "\x001", '\x7f', "\x7f"))
println(('\'', "'", '"', "\u200b", '\u200b', "\U1f600", '\U1f600'))
println(("\xff", '\xff', "\xc0\x80", '\xc0\x80', "\ud800", '\ud800', "a\xe2\x88"))
println(("\u2000a", "\u20001", "\U10ffff", "\U0010ffff1"))
println(typeof("a"), typeof('a'), " ", typeof(("a", 'b')))
println(isa("a", String), isa('a', Char), isa("a", AbstractString), isa('a', AbstractChar), isa("a", Char))
println("a" == "a", "a" == "b", 'a' == 'a', 'a' == "a", "a" === "a", 'a' === 'b', "a" != "a", ("a", 1) == ("a", 1))
println("" == "", 'a' == 97, "1" == 1)
struct P
    s
    c
end
println(P("x", 'y'))
struct Q
    s::String
end
println(Q("z"))
f(x::String) = "string"
f(x::Char) = "char"
f(x) = "other"
println(f("a"), f('a'), f(1))
g(x::AbstractString) = 1
println(g("q"))
t = ("tuple", 'x')
println(t[1], t[2], length(t))
println(:sym, " ", (:a, "a", 'a'))
x = if "a" == "a"
    "yes"
else
    "no"
end
println(x)
"last value"
