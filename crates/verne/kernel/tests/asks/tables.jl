# asks: iddict itself 12 6
# asks: idset itself 6 3
# Six keys put into an `IdDict` and read again, and three of them put into an `IdSet`, which looks first and then puts.
mutable struct Key; x::Int; end
function f()
    d = IdDict{Any,Any}(); ks = Any[Key(i) for i in 1:6]; n = 0
    for k in ks; d[k] = 1; end
    for k in ks; n += d[k]::Int; end
    s = Base.IdSet{Any}()
    for i in 1:3; push!(s, ks[i]); end
    n
end
f()
