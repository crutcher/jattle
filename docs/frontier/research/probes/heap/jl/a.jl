mutable struct M; x::Int; end
struct I; x::Int; y; end
struct F; x::Float64; end
a=M(1); b=M(1)
println(a===b, " ", a==b, " ", isequal(a,b), " ", hash(a)==hash(b))
println(I(1,"s")===I(1,"s"), " ", I(1,a)===I(1,b), " ", F(NaN)===F(NaN), " ", F(0.0)===F(-0.0))
println((1,[1])===(1,[1]), " ", "ab"===string('a','b'))
println(a); println([a,b]); 
r=Ref{Any}(); println(isassigned(r)); 
m=Memory{Any}(undef,2); println(m); v=Vector{Any}(undef,2); println(v)
mi=Memory{Int}(undef,2); println(isassigned(mi,1))
x=[1]; x2=x; push!(x,2); println(x2)
v=[1,2]; r=v.ref; push!(v, 3,4,5,6,7,8,9,10); println(r.mem === v.ref.mem, " ", v.ref.mem === r.mem, " ", length(r.mem))
u=Union{Int,Float64}[1,2.0]; println(u, " ", typeof(u[1]))
v=Any[]; push!(v,v); println(v); 
mutable struct N; next; end; n=N(nothing); n.next=n; println(n)
println(Dict(M(i)=>i for i in 1:5))
println(IdDict(M(i)=>i for i in 1:5))
println(objectid(a) isa UInt, " ", objectid((1,a))==objectid((1,a)), " ", objectid("ab")==objectid(string('a','b')))
