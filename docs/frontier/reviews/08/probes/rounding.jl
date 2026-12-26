# How often is rc1's Float64 math not correctly rounded? Compares each result with MPFR at 512 bits,
# rounded to nearest. Inputs as in research/probes/fidelity/libm_s.jl (seeded Xoshiro(7)).
using Random
setprecision(BigFloat, 512)
x = Xoshiro(7)
for (n, f, g) in ((:exp, exp, () -> 40rand(x) - 20), (:log, log, () -> 100rand(x)), (:sin, sin, () -> 1000rand(x)),
                  (:cos, cos, () -> 1000rand(x)), (:tan, tan, () -> 10rand(x)), (:sinh, sinh, () -> 10rand(x) - 5),
                  (:cosh, cosh, () -> 10rand(x) - 5), (:asin, asin, () -> 2rand(x) - 1), (:atan, atan, () -> 10rand(x) - 5),
                  (:cbrt, cbrt, () -> 100rand(x)), (:pow25, v -> v^2.5, () -> 100rand(x)), (:ipow7, v -> v^7, () -> 10rand(x)),
                  (:sqrt, sqrt, () -> 100rand(x)))
    bad = 0; N = 20000
    for i in 1:N
        v = g()
        exact = n === :pow25 ? big(v)^big"2.5" : n === :ipow7 ? big(v)^7 : f(big(v))
        bad += f(v) != Float64(exact, RoundNearest)
    end
    println(rpad(n, 6), " not correctly rounded: ", bad, " of ", N)
end
