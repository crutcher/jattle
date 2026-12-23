struct S0 end
struct S1 end
h(x) = 1
function f(n)
 s=0
 i=0
 while i<n
  i+=1
  s+=h(i)
 end
 s
end
println(f(20000))
