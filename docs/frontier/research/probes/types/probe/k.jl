if ARGS[1]=="tu"
  x=Ref{Tuple{Union{Int,String}}}; y=Ref{Union{Tuple{Int},Tuple{String}}}
else
  y=Ref{Union{Tuple{Int},Tuple{String}}}; x=Ref{Tuple{Union{Int,String}}}
end
println(ARGS[1], ": ", x, " | ", y, " | ", x===y)
println(Tuple{Union{Int,String}} === Union{Tuple{Int},Tuple{String}})
