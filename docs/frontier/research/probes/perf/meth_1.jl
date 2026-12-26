m(a::Int,b::Int,c::Int) = 1
function f(n)
 s=0
 i=0
 while i<n
  i+=1
  s+=m(1,1,1)
 end
 s
end
println(f(10000))
