# compare: structure
# A Dict keyed by mutable objects is ordered by their addresses, and a Set of them too: Julia prints
# the same values in an order that changes from run to run (ADR 0008's Any class).
mutable struct K
    n::Int
end
Base.show(io::IO, k::K) = print(io, "K(", k.n, ")")
keys = [K(i) for i in 1:8]
d = Dict(k => k.n * 10 for k in keys)
println(d)
println(Set(keys))
println(IdDict{Any, Any}(k => string(k.n) for k in keys))
println((first = keys[1], rest = Set(keys[2:3])))
println("total: ", sum(values(d)))
