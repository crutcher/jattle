# Is x^n correctly rounded? Against MPFR at 512 bits, for rc1's x^n and for pow_body with every muladd fused.
include(joinpath(@__DIR__, "pow_copies.jl"))
using Random
setprecision(BigFloat, 512)
x = Xoshiro(7)
for n in (7, 30, -5)
  bad_julia = 0; bad_fma = 0; maxulp_j = 0.0; maxulp_f = 0.0; N = 20000
  for i in 1:N
    v = 10rand(x) ^ (n > 100 ? 0.01 : 1.0)
    ex = big(v)^n; cr = Float64(ex, RoundNearest)
    j = v^Base.inferencebarrier(n); f = pb_fma(v, n)
    bad_julia += j != cr; bad_fma += f != cr
    isfinite(cr) && cr != 0 && (maxulp_j = max(maxulp_j, Float64(abs(big(j) - ex) / eps(cr))); maxulp_f = max(maxulp_f, Float64(abs(big(f) - ex) / eps(cr))))
  end
  println("n=$n  x^n not CR: $bad_julia (max err $(round(maxulp_j, digits=3)) ulp)   pow_body with every muladd fused: $bad_fma (max $(round(maxulp_f, digits=3)) ulp)  of $N")
end
