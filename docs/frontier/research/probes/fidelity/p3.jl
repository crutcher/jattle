a=Base.inferencebarrier(0.1); b=Base.inferencebarrier(10.0); c=Base.inferencebarrier(-1.0)
f(a,b,c)=muladd(a,b,c); g(a,b,c)=a*b+c
println(f(a,b,c), " ", g(a,b,c), " ", muladd(0.1,10.0,-1.0), " ", Core.Intrinsics.have_fma(Float64))
