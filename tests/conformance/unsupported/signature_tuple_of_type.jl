# `Type{…}` inside `Tuple{…}` in a signature (#764): refused until a tuple that holds a type has Julia's
# type (#1004). Verne gives `(Bool, 2)` the type `Tuple{Core.TypeEgal{Bool}, Int}`, so the second method
# would take it, where Julia calls the first.
f(x) = 1
f(x::Tuple{Type{Bool}, Int}) = 2
println(f((Bool, 2)))
