include_string(Main, split(read("v.jl",String),"ng=0")[1])
println("witness: ", (Ref{Ref}, Ref{Int}), " ", Tuple{Ref{Ref},Ref{Int}} <: (Tuple{Ref{Ref},Ref{S}} where S), " in b: ", Tuple{Ref{Ref},Ref{Int}} <: (Tuple{S,Ref{S}} where S))
ms=Base.morespecific
function main()
  Random.seed!(3)
  U=Any[]; while length(U)<700; t=try sig() catch; continue end; push!(U,t) end
  append!(U,Any[Tuple{Any,Any},Tuple{Int,Any},Tuple{Int,Int},Tuple{T,T} where T,Tuple{Number,Number},Tuple{Union{Int,String},Any}])
  N=length(U)
  S=[try U[i]<:U[j] catch; false end for i in 1:N, j in 1:N]
  M=[try ms(U[i],U[j]) catch; false end for i in 1:N, j in 1:N]
  nt=0; ex=nothing; as=0; asx=nothing; str=0; strx=nothing
  for i in 1:N, j in 1:N
    M[i,j] && M[j,i] && (as+=1; asx===nothing && (asx=(U[i],U[j])))
    S[i,j] && !S[j,i] && !M[i,j] && (str+=1; (strx===nothing||length(string(U[i],U[j]))<length(string(strx))) && (strx=(U[i],U[j])))
    S[i,j] || continue
    for k in 1:N
      S[j,k] && !S[i,k] && (nt+=1; (ex===nothing || length(string(U[i],U[j],U[k]))<length(string(ex))) && (ex=(U[i],U[j],U[k])))
    end
  end
  println("N=",N," <: intransitive triples ",nt," ",ex)
  println("specificity both ways ",as," ",asx)
  println("strict subtype not morespecific ",str," ",strx)
  # 3-cycles in morespecific
  c=0; cx=nothing
  for i in 1:N, j in 1:N
    M[i,j] || continue
    for k in 1:N
      M[j,k] && M[k,i] && (c+=1; (cx===nothing||length(string(U[i],U[j],U[k]))<length(string(cx))) && (cx=(U[i],U[j],U[k])))
    end
  end
  println("specificity 3-cycles ",c," ",cx)
end
main()
