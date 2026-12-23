# muladd under each command line: called through the generic function, as a*b+c, and as the bare intrinsic;
# then which float reductions the system image holds compiled code for.
a=Base.inferencebarrier(0.1); b=Base.inferencebarrier(10.0); c=Base.inferencebarrier(-1.0)
f(a,b,c)=muladd(a,b,c); g(a,b,c)=a*b+c; h(a,b,c)=Core.Intrinsics.muladd_float(a,b,c)
println("user muladd ", f(a,b,c), " a*b+c ", g(a,b,c), " intrinsic ", h(a,b,c), " fma ", fma(a,b,c), " have_fma ", Core.Intrinsics.have_fma(Float64))
# A Base function that uses muladd and is surely in the sysimage: exp
println("exp(1.5) ", reinterpret(UInt64, exp(Base.inferencebarrier(1.5))))
# @evalpoly in a user function
p(x) = @evalpoly(x, 1.0, 0.5, 0.25, 0.125)

for f in (Base.mapreduce_impl, Base.muladd, Base.sum, Base._mapreduce)
  for m in methods(f)
    for mi in Base.specializations(m)
      ci = isdefined(mi, :cache) ? mi.cache : nothing
      while ci !== nothing
        if ci.invoke != C_NULL && occursin("Float", string(mi.specTypes))
          println(f, "  ", mi.specTypes)
        end
        ci = isdefined(ci, :next) ? ci.next : nothing
      end
    end
  end
end
