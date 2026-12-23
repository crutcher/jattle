const B = joinpath(get(ENV, "JULIA_SRC", "../julia"), "base")  # a Julia checkout at v1.14.0-rc1
tot=Dict{Symbol,Int}(); evl=Ref(0); files=String[]
function walk(f); push!(files,f); isfile(f)||return
  function go(e); e isa Expr || return
    if e.head===:macrocall; n=Symbol(replace(string(e.args[1]),"Core."=>"")); tot[n]=get(tot,n,0)+1; end
    if e.head===:call && e.args[1]===:include && e.args[end] isa String; walk(normpath(joinpath(dirname(f),e.args[end]))); end
    foreach(go,e.args); end
  go(Meta.parseall(read(f,String))); end
walk(joinpath(B,"boot.jl")); walk(joinpath(B,"Base_compiler.jl"))
println(length(tot)," distinct macros in boot+Base_compiler closure; calls=",sum(values(tot)))
for (k,v) in sort(collect(tot),by=last,rev=true); print(k,"=",v,"; "); end; println()
nm=0; seen=Set{Method}()
Base.visit(Core.methodtable) do m; (m.module===Base||m.module===Core) && push!(seen,m); true; end
println("methods in Base+Core sysimage: ",length(seen), " generated: ", count(m->isdefined(m,:generator), seen))
