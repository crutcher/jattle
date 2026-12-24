# A struct whose field type names the struct (#1008): Verne reads the field types before the struct exists.
struct B
    x::Union{Nothing, Tuple{B}}
end
println(B(nothing).x)
