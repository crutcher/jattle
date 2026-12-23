B = joinpath(get(ENV, "JULIA_SRC", "../julia"), "base")  # a Julia checkout at v1.14.0-rc1
src=read(joinpath(B,"Base_compiler.jl"),String)
files=Set(String[m.captures[1] for m in eachmatch(r"^include\(\"([^\"]+)\"\)"m, src)]); push!(files,"boot.jl")
ms=Set{Method}(); Base.visit(Core.methodtable) do m; push!(ms,m); true; end
inA(m)= any(f->endswith(String(m.file),f) && !occursin("Compiler",String(m.file)), files)
A=filter(inA,collect(ms)); println("files=",length(files)," methods in slice A files=",length(A))
c=Dict{Any,Int}(); for m in ms; k=Base.unwrap_unionall(m.sig).parameters[1]; c[k]=get(c,k,0)+1; end
for (k,v) in sort(collect(c),by=last,rev=true)[1:8]; println(v," ",k); end
println(Base.get_world_counter())
