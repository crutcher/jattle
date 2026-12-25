# Docstrings (#2076): the documented definition runs and gives its value, and the text is dropped (Verne
# keeps no docs yet). A name or a signature documented alone defines nothing.
"Adds one."
f(x) = x + 1
println(f(2))

"""
    g(x)

Twice `x`.
"""
function g(x)
    2x
end
println(g(21))

@doc "A written-out `@doc`." h(x) = 5
println(h(0))

"A point."
struct P
    a
end
println(P(4).a)

"An abstract type."
abstract type A end

"A subtype."
struct Q <: A end
println(Q() isa A)

"A global."
y = 3
println(y + 1)

"A function with no method yet."
function k end
k(x) = 6
println(k(0))

v = begin
    "A definition's value is the definition's."
    m(x) = 7
end
println(v(0))

"Documented alone: the name isn't evaluated."
not_defined

"A signature alone."
also_not_defined(x::Int, ys...; k = 1)

"A signature with a static parameter."
nor_this(x::T) where T <: Integer

"Several at once."
one_more, and_another(x)
println("done")
