# `convert` to a tuple type (#2344), element by element; a typed field converts alike.
println(convert(Tuple{Int, Float64}, (true, 3)))
println(convert(Tuple{AbstractFloat}, (2,)))
println(convert(Tuple{Int, Int}, (1, 2)))
struct P
    t::Tuple{Float64, Int}
end
println(P((1, 2.0)))
