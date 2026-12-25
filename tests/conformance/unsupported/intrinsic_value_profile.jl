# A call through an intrinsic's value (#1607) runs in Julia's interpreter, which calls C: `ceil_llvm`
# keeps a signalling NaN there, where compiled code quiets it (ADR 0008's note on #923). Which of the
# two a call gets depends on Julia's inference, so Verne refuses the arguments on which they differ.
# Lifted by: #1858
c = Core.Intrinsics.ceil_llvm
println(c(1.5))
snan = Core.Intrinsics.bitcast(Float64, 9218868437227405313)
println(Core.Intrinsics.bitcast(Int64, c(snan)))
