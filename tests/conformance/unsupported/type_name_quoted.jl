# A type whose name isn't a valid one (#1856): Julia prints it in `var"…"` (`var"a b"()`), which types
# does only for a closure's `#…` name, so Verne refuses to declare it.
# Lifted by: #1856
println(1)
struct var"a b" end
println(var"a b"())
