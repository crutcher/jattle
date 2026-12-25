include(ARGS[1])
ci = code_typed(Plain.dot, (Vector{Float64},Vector{Float64}))[1][1]
s = Set(); for st in ci.code; st isa Expr && st.head===:call && push!(s, (typeof(st.args[1]), st.args[1])); end
for x in s; println(x[1], " ", x[1]===GlobalRef ? (x[2], typeof(getglobal(x[2].mod,x[2].name))) : typeof(x[2]) ); end
println([st for st in ci.code if st isa Core.PhiNode][1:3])
