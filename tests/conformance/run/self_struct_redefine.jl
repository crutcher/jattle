# A struct whose field types name it, defined again the same (#1008, layer 3; #2443): 1.14 keeps the old type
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
# The union's members in the other order: the same type, so the old one is kept (#2443).
struct N
    v::Int
    next::Union{Nothing, N}
end
b = N(1, nothing)
T2 = N
struct N
    v::Int
    next::Union{N, Nothing}
end
println(b isa N, " ", T2 === N)
# Another field type: a new type, bound (#2443).
struct K
    v::Int
    next::Union{Nothing, K}
end
c = K(1, nothing)
T3 = K
struct K
    v::Int
    next::Union{Int, K}
end
println(c isa K, " ", T3 === K)
println(K(2, 3))
