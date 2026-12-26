# A struct whose field types name it, defined again the same (#1008, layer 3): 1.14 keeps the old type
# (`_equiv_typedef`), so an instance made before is still of the type the name holds.
struct L
    v::Int
    next::Union{Nothing, L}
end
a = L(1, nothing)
T1 = L
struct L
    v::Int
    next::Union{Nothing, L}
end
println(a isa L, " ", T1 === L)
println(L(2, a))
mutable struct M
    y::Union{M, Nothing}
    z::Int
end
M1 = M
mutable struct M
    y::Union{M, Nothing}
    z::Int
end
println(M1 === M)
m = M(nothing, 1)
m.y = M(m, 2)
println(m.y.z, " ", m.y.y === m)
