# How far rc1's x^n, and pow_body with a fused last step (#917's fix), are from the nearest Float64, by the
# range of the result. Rechecks #917's table, with its own inputs. Usage: julia pow_ranges.jl [N]
include(joinpath(@__DIR__, "pow_copies.jl"))
using Random
setprecision(BigFloat, 512)
@noinline run(x, n) = x^n
# ulp of the nearest Float64
err(r, ex, cr) = Float64(abs(big(r) - ex) / big(eps(cr)))
function row(name, N, pick)
    r = Xoshiro(917); bad = [0, 0]; worst = [0.0, 0.0]; fixed = broken = tot = 0
    while tot < N
        t = pick(r); t === nothing && continue
        x, n = t; ex = big(x)^n; cr = Float64(ex, RoundNearest)
        (isfinite(cr) && !iszero(cr)) || continue
        tot += 1; a = run(x, n); b = pb_fma(x, n)
        for (i, v) in enumerate((a, b)); bad[i] += v != cr; worst[i] = max(worst[i], err(v, ex, cr)); end
        fixed += a != cr && b == cr; broken += a == cr && b != cr
    end
    pct(k) = string(round(100k / N, digits = 2), "%")
    println(rpad(name, 35), "rc1: ", pct(bad[1]), " wrong, worst ", round(worst[1], digits = 3), " ulp; fused last step: ", pct(bad[2]),
            ", worst ", round(worst[2], digits = 3), " ulp; fixed ", fixed, ", broken ", broken)
end
# x with x^n near 2^e, for a random n with 4 <= |n| <= 24576 (n >= -4096, the squaring range)
function near(r, lo, hi)
    n = rand(r, Bool) ? rand(r, 4:24576) : -rand(r, 4:4096)
    e = lo + (hi - lo) * rand(r)
    x = 2.0^(e / n)
    x, n
end
function main(N)
    println("Julia ", VERSION, ", ", N, " inputs a row, against MPFR at 512 bits")
    row("normal, 2^-969 to 2^1023", N, r -> near(r, -969.0, 1023.0))
    row("just above subnormal, to 2^-969", N, r -> near(r, -1022.0, -969.0))
    row("subnormal", N, r -> near(r, -1074.0, -1022.0))
    row("n == 3 (x*x*x), x in 1/4 to 4", N, r -> (0.25 + 3.75rand(r), 3))
    row("n == -2 (inv(x)^2), x in 1/4 to 4", N, r -> (0.25 + 3.75rand(r), -2))
end
main(isempty(ARGS) ? 20000 : parse(Int, ARGS[1]))
