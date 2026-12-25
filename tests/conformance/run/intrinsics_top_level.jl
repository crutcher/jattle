# Core.Intrinsics' float functions called at top level (#1595), where Julia's interpreter calls C for an
# intrinsic. Every value here is one on which the interpreter and compiled code agree: no NaN, no
# conversion out of range, no `muladd_float` (unfused there). Verne refuses the others at top level
# (#1648: unsupported/intrinsic_top_level_*.jl); run/intrinsics.jl has the compiled profile's edges, in
# functions.
println(Core.Intrinsics.add_float(1.5, 2.25))
println(Core.Intrinsics.mul_float(0.1, 3.0))
println(Core.Intrinsics.sqrt_llvm(2.0))
println(Core.Intrinsics.fptosi(Int64, -2.7))
println(Core.Intrinsics.bitcast(Int64, 1.0))
println(Core.Intrinsics.lt_float(1.0, 2.0))
println(Base.div_float(1.0, 3.0))
println(Base.fma_float(0.1, 10.0, -1.0))
x = 2.0
y = Core.Intrinsics.sub_float(x, Core.Intrinsics.rint_llvm(0.5))
println(y)
