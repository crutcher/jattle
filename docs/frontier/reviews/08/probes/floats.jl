# Float observables a conformance program might print, one per line.
v = [1/i for i in 1:1000]; w = Float32[1/i for i in 1:1000]; r = [sin(i) for i in 1:5000]
println("sum v       ", sum(v))
println("sum w       ", sum(w))
println("sum r       ", sum(r))
println("prod        ", prod(1 .+ v ./ 1000))
println("maximum     ", maximum(r), " ", minimum(r))
println("mean-like   ", sum(r) / length(r))
println("dot-like    ", sum(v .* v))
println("cumsum end  ", cumsum(v)[end])
println("muladd      ", muladd(Base.inferencebarrier(0.1), 10.0, -1.0))
println("muladd lit  ", muladd(0.1, 10.0, -1.0))
println("fma         ", fma(Base.inferencebarrier(0.1), 10.0, -1.0))
f(x) = @evalpoly(x, 1.0, 0.5, 0.25, 0.125, 0.0625)
println("evalpoly    ", f(Base.inferencebarrier(0.1)))
g(a, b, c) = a * b + c
println("a*b+c       ", g(Base.inferencebarrier(0.1), 10.0, -1.0))
function fm(v); s = 0.0; @fastmath for x in v; s += x; end; s; end
println("fastmath    ", fm(v))
function sm(v); s = 0.0; @simd for x in v; s += x; end; s; end
println("simd        ", sm(v))
println("exp sinh    ", exp(1.5), " ", sinh(0.3), " ", cosh(4.2), " ", asin(0.7), " ", tanh(1.1))
println("sin big     ", sin(1e22), " ", cos(123.456), " ", tan(7.5))
println("pow         ", 1.1^Base.inferencebarrier(30), " ", 1.1^30, " ", 2.0^0.5, " ", 1.1^Base.inferencebarrier(30.0))
println("NaN bits    ", reinterpret(UInt64, 0.0/Base.inferencebarrier(0.0)), " ", reinterpret(UInt64, sqrt(Base.inferencebarrier(-1.0))))
println("Float16     ", Float16(1)/3, " ", Float16(0.1) * Float16(3))
println("hash float  ", hash(0.5), " ", hash(1.0), " ", hash(1.5f0))
println("rand seeded ", rand(Base.Random.Xoshiro(1)), " ", rand(Base.Random.Xoshiro(1), 1:100))
