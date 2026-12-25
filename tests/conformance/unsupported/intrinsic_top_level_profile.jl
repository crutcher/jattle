# A direct call of an intrinsic at top level (#1648) runs in Julia's interpreter, which calls C: `ceil_llvm`
# keeps a signalling NaN there, where compiled code quiets it (ADR 0008's note on #923). Verne calls it by
# its path, as through its value (#1607), and refuses the arguments on which the two profiles differ. In a
# function the call is compiled, and Verne gives compiled code's answer (run/intrinsics.jl).
# Lifted by: #1858
println(Core.Intrinsics.ceil_llvm(1.5))
snan = Core.Intrinsics.bitcast(Float64, 9218868437227405313)
println(Core.Intrinsics.bitcast(Int64, Core.Intrinsics.ceil_llvm(snan)))
