# `"a" < 'b'` reports `isless(::String, ::Char)`, which has no method (#1675, #1682): Julia scores each of
# `isless`'s methods by the parameters its arguments match, and lists the best three, ties in table order.
println(1)
println("a" < 'b')
