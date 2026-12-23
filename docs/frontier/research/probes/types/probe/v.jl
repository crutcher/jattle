# fuzz typeintersect laws on small parametric signatures
using Random; Random.seed!(1)
base = [Int,String,Float64,Real,Integer,Number,Any,Union{Int,String},Union{Int,Float64},Union{}]
bnds = [Any,Real,Integer,Union{Int,String},Int]
function gen(vars,d)
  r=rand(1:(d>0 ? 7 : 3))
  r==1 && return rand(base[1:end-1])
  r<=3 && return rand(vars)
  r==4 && return Ref{gen(vars,d-1)}
  r==5 && return Union{gen(vars,d-1),gen(vars,d-1)}
  r==6 && return Tuple{gen(vars,d-1),gen(vars,d-1)}
  return Ref
end
function sig()
  T=TypeVar(:T,rand(bnds)); S=TypeVar(:S,rand(bnds))
  t=Tuple{gen([T,S],2),gen([T,S],2)}
  UnionAll(T,UnionAll(S,t))
end
ng=0; bad=Dict{Symbol,Any}(); cnt=Dict{Symbol,Int}()
function hit(k,w) global cnt, bad; cnt[k]=get(cnt,k,0)+1; haskey(bad,k) || (bad[k]=w) end
for n in 1:20000
  a=try sig() catch; continue end; b=try sig() catch; continue end
  global ng+=1
  try
    i=typeintersect(a,b); j=typeintersect(b,a)
    (i<:a && i<:b) || hit(:meet_not_below,(a,b,i))
    (i==j) || hit(:not_commutative,(a,b,i,j))
    (a<:b) && !(i==a) && hit(:sub_not_absorbing,(a,b,i))
    typeintersect(a,a)==a || hit(:not_idempotent,(a,typeintersect(a,a)))
    a<:a || hit(:not_reflexive,a)
  catch e
    hit(:error,(a,b,typeof(e)))
  end
end
println("pairs ",ng); for (k,v) in cnt println(k," ",v,"  e.g. ",bad[k]) end
