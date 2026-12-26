# A refusal probe. The final indexing operation keeps the answer a word.
t001() = push!([1], 2)[2]
t002() = push!(Int[], 3)[1]

#= flatten
{"function":"push!", "types":["Vector{Int}", "Int"], "module":"Push", "source":"array.jl", "line":1353}
=#
