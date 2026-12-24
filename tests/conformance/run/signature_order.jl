# A signature's types are read left to right, a plain name before a later curly's (#764).
print(1)
f(a::First, b::Union{Second, Int}) = a
