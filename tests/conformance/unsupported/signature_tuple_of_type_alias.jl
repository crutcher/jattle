# As `signature_tuple_of_type`, by other names for `Tuple` and `Type` (#764, #1004): a curly's head that
# isn't known to be harmless is refused there too.
T = Tuple
f(x) = 1
f(x::T{Type{Bool}, Int}) = 2
println(f((Bool, 2)))
