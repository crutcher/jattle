# Call sites for the ordinary path generator. See beyond.ts.
front(a::Vector{Int}, x::Int) = pushfirst!(a, x)
hint(a::Vector{Int}, n::Int) = sizehint!(a, n)
evens(n::Int) = [i for i in 1:n if iseven(i)]
t001() = front([2,3], 1)[1]
t002() = hint([1,2], 9)[2]
t003() = evens(3)[1]
