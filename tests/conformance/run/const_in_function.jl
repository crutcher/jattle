# `const` inside a function is a syntax error from lowering (#1867), after what runs before.
println(1)
f() = (const z = 1)
