f0() = div(1, 0)
f1() = (f0(); 8)
try; f1(); catch; println(1); end
println(2)
