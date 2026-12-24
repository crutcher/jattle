# A struct's supertype is read before its fields' types (#764).
print(1)
struct A <: First
    x::Union{Second, Int}
end
