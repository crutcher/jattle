# A struct's field type that isn't a type (#768): Julia's general TypeError, in the type's name and
# "type definition". (A field type is a name or a curly of names; `N` here holds a number.)
struct P
    x::Int
end
println(P(1))
N = 3
struct Q
    a::N
end
