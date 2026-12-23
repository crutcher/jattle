# A field typed `Union{Nothing, Bool}`, set to a number that is no `Bool` (#836).
mutable struct M
    b::Union{Nothing, Bool}
end
m = M(0)
println(m)
m.b = 2
