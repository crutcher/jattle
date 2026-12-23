# A struct with a typed field, called with the wrong arity (#740): Julia lists both default
# constructors, `Point(::Int64, ::Any)` and the converting `Point(::Any, ::Any)`.
struct Point
    x::Int
    y
end
Point(1)
