g(x::Ref{T}) where T = T
A=Ref{Tuple{Union{Int,String}}}(("a",)); B=Ref{Union{Tuple{Int},Tuple{String}}}(("a",))
order = ARGS[1]=="ab" ? (A,B) : (B,A)
for v in order println(ARGS[1]," ",typeof(v)," -> ",g(v), "  invokelatest sparam") end
println("types identical? ", typeof(A)===typeof(B))
