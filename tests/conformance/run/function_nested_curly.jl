# Methods whose parameter types are curlies inside curlies (#764): an inner curly's type is computed
# before the outer one's.
f(x::Union{Int, Tuple{}}) = 1
f(x::Tuple{Int, Union{Int, Bool}}) = 2
f(x) = 3
println(f(5))
println(f(()))
println(f((1, true)))
println(f((1, 2)))
println(f((true, 1)))
println(f(1.5))
