using Random
x=Xoshiro(7)
for (n,f,g) in ((:exp,exp,()->40rand(x)-20),(:log,log,()->100rand(x)),(:sin,sin,()->1000rand(x)),(:cos,cos,()->1000rand(x)),(:tan,tan,()->10rand(x)),(:asin,asin,()->2rand(x)-1),(:atan,atan,()->10rand(x)-5),(:sinh,sinh,()->10rand(x)-5),(:cosh,cosh,()->10rand(x)-5),(:tanh,tanh,()->4rand(x)-2),(:asinh,asinh,()->10rand(x)-5),(:acosh,acosh,()->1+10rand(x)),(:atanh,atanh,()->2rand(x)-1),(:expm1,expm1,()->4rand(x)-2),(:log1p,log1p,()->4rand(x)),(:cbrt,cbrt,()->100rand(x)),(:pow,v->v^2.5,()->100rand(x)),(:ipow,v->v^7,()->10rand(x)))
  for i in 1:200000; v=g(); println(n," ",reinterpret(UInt64,v)," ",reinterpret(UInt64,f(v))); end
end
