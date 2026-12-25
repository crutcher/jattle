x = eval(:(Ref{Union{Tuple{Int},Tuple{String}}}))
y = eval(:(Ref{Tuple{Union{Int,String}}}))
println(x, " | ", y)
