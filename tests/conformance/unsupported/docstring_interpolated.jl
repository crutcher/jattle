# An interpolated docstring (#2076): Julia evaluates its parts when it documents the definition, so
# lowering can't drop it as it drops a literal docstring's text. Not supported yet.
# Lifted by: #2133
println(1)
"Version $(1 + 1)."
f(x) = x
println(f(2))
