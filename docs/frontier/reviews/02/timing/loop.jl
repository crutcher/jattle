function f(n)
 s = 0
 i = 0
 while i < n
  i += 1
  s += i
 end
 s
end
println(f(10000000))
