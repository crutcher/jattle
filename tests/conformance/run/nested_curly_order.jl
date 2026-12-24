# A signature's types are read left to right, an inner curly's names where they stand (#764): the first
# undefined one is the error.
print(1)
f(a::Tuple{Int, Union{Bool, First}}, b::Second, c::Union{Third, Int}) = a
print(2)
