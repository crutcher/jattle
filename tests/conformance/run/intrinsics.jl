# Core.Intrinsics' float functions by their paths (#1595), each called inside a function, where Julia
# compiles it. The profile is compiled code: at top level Julia's interpreter calls C for an intrinsic,
# whose NaNs differ (ADR 0008's note on #923: `ceil_llvm` keeps a signalling NaN, `fptosi(1e300)` is 0).
# Verne gives the compiled answers everywhere. The arguments come from the top level, so that no call is
# folded at compile time.
f64(w) = Core.Intrinsics.bitcast(Float64, w)
bits(x) = Core.Intrinsics.bitcast(Int64, x)
add(a, b) = Core.Intrinsics.add_float(a, b)
sub(a, b) = Core.Intrinsics.sub_float(a, b)
mul(a, b) = Core.Intrinsics.mul_float(a, b)
quo(a, b) = Core.Intrinsics.div_float(a, b)
neg(a) = Core.Intrinsics.neg_float(a)
mag(a) = Core.Intrinsics.abs_float(a)
sign_of(a, b) = Core.Intrinsics.copysign_float(a, b)
root(a) = Core.Intrinsics.sqrt_llvm(a)
up(a) = Core.Intrinsics.ceil_llvm(a)
down(a) = Core.Intrinsics.floor_llvm(a)
toward0(a) = Core.Intrinsics.trunc_llvm(a)
near(a) = Core.Intrinsics.rint_llvm(a)
fused(a, b, c) = Core.Intrinsics.fma_float(a, b, c)
to_int(a) = Core.Intrinsics.fptosi(Int64, a)
to_float(n) = Core.Intrinsics.sitofp(Float64, n)
fast_fma() = Core.Intrinsics.have_fma(Float64)
order(a, b) = (Core.Intrinsics.eq_float(a, b), Core.Intrinsics.ne_float(a, b), Core.Intrinsics.lt_float(a, b), Core.Intrinsics.le_float(a, b))
# `Base.x` is the same function: Base imports Core.Intrinsics' names.
base_add(a, b) = Base.add_float(a, b)

println((add(0.1, 0.2), sub(1.0, 0.25), mul(1.5, -2.0), quo(1.0, 3.0)))
println((quo(1.0, 0.0), quo(-1.0, 0.0), neg(2.5), mag(-0.0), sign_of(3.0, -1.0)))
println((root(2.0), up(1.5), down(-1.5), toward0(-2.7), near(2.5), near(3.5), near(-0.5)))
println((fused(0.1, 10.0, -1.0), mul(0.1, 10.0) - 1.0))
println((to_int(2.7), to_int(-2.7), to_float(3), to_float(-9007199254740993)))
println((bits(1.0), f64(4607182418800017408), bits(-0.0)))
println(fast_fma())
println(order(1.0, 1.0))
println(order(1.0, 2.0))
println(order(0.0, -0.0))
println(base_add(1.5, 2.25))
# The NaNs, as compiled code gives them: Inf - Inf is the default NaN; a signalling NaN comes out of
# `ceil_llvm` quieted, its payload kept; a NaN compares false; `fptosi` out of range is typemin.
println(bits(sub(Inf, Inf)))
println(bits(up(f64(9218868437227405313))))
println(order(NaN, 1.0))
println(to_int(1.0e300))
