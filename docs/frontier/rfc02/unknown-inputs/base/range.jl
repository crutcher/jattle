# Check both ends of the loop and the empty range.
collected(n::Int) = collect(1:n)
t001() = collected(3)[2]
t002() = length(collected(0))
t003() = length(collected(-2))

#= flatten
{"function":"collected", "types":["Int"], "module":"Collected", "proof":"collect"}
=#
