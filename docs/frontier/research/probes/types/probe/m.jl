s(n,x)=println(n," => ",x)
s("sparam from Type{}", (f(::Type{T}) where T = T; f(Union{Int,Int8})))
# unbound sparam error at use; morespecific/diag
g(::Vararg{T}) where T = @isdefined(T)
s("g()", g())
# intersect env
r = ccall(:jl_type_intersection_with_env, Any, (Any,Any), Tuple{typeof(g),Int,Int}, only(methods(g)).sig)
s("env", r)
struct W{T<:Real} end
s("W{T} where T>:String", try W{T} where T>:String catch e sprint(showerror,e) end)
s("field order", fieldnames(UnionAll))
s("Vararg N var sparam", (h(::NTuple{N,Any}) where N = N; h((1,2,3))))
s("Int in type param", (typeof(Val{3}), Val{3} <: Val{N} where N, Val{(:a,1)}))
s("isa Type{<:}", Vector{Int} isa Type{<:AbstractVector})
s("wrapper", (Array{Int} , Base.unwrap_unionall(Array).parameters))
