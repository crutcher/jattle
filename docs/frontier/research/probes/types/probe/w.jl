include_string(Main, split(read("v.jl",String),"ng=0")[1])
# classify failures, preferring the smallest
best=Dict{Symbol,Any}()
cnt=Dict{Symbol,Int}()
for n in 1:20000
  a=try sig() catch; continue end; b=try sig() catch; continue end
  i=typeintersect(a,b)
  x=i<:a; y=i<:b
  if !(x&&y)
    k = i==Union{} ? :bot : (x ? :not_b : y ? :not_a : :neither)
    cnt[k]=get(cnt,k,0)+1
    (!haskey(best,k) || length(string(a,b,i))<length(string(best[k]))) && (best[k]=(a,b,i,x,y))
  end
end
println(cnt); foreach(println, values(best))
a=Tuple{T,Ref} where T<:Real; b=Tuple{T,Ref{Ref{T}}} where T<:Union{Int,String}; i=typeintersect(a,b)
println((i, i<:a, i<:b))
# value-level: intersection empty although both contain a value?
miss=0; ex=nothing
ground=Any[Int,String,Float64,Ref{Int},Ref{String},Ref{Real},Ref{Any},Ref{Union{Int,String}},Ref{Ref{Int}},Tuple{Int,Int},Tuple{Int,String},Ref{Tuple{Int,Int}}]
Random.seed!(2)
for n in 1:20000
  a=try sig() catch; continue end; b=try sig() catch; continue end
  i=typeintersect(a,b)
  for g in ground, h in ground
    c=Tuple{g,h}
    if c<:a && c<:b && !(c<:i)
      global miss+=1; global ex; (ex===nothing || length(string(a,b,i,c))<length(string(ex))) && (ex=(a,b,i,c))
      break
    end
  end
end
println("missing concrete witnesses: ",miss," ",ex)
