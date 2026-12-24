# `Type{…}` inside `Tuple{…}` in a struct's field type (#764): refused until a tuple that holds a type has
# Julia's type (#1004). Verne would let `S((Bool, 2))` be made, where Julia throws a `TypeError`.
struct S
    x::Tuple{Type{Bool}, Int}
end
println(S)
