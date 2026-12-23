h(x) = 1
function f(n)
 t = (1,)
 s=0
 i=0
 while i<n
  i+=1
  t = (t,)
  s+=h(t)
 end
 s
end
println(f(200))
