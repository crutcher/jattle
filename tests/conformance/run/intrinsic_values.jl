# The float intrinsics as values (#1607): each is a `Core.IntrinsicFunction`, a primitive type under
# `Core.Builtin`. `print` writes its name and `show` its path. A call through the value goes through
# Julia's interpreter, which calls C, and whose answers differ from compiled code's on some arguments
# (ADR 0008's note on #923): every call here uses values on which the two agree.
f = Core.Intrinsics.add_float
println(typeof(f))
println(f)
print(f, "\n")
println(repr(f))
println(string(f, 1))
println((f, 1))
println((Core.Intrinsics.sqrt_llvm,))
struct Holder
    op
end
println(Holder(Core.Intrinsics.mul_float))
println(f isa Function)
println(typeof(f) <: Function)
println(f === Core.Intrinsics.add_float, " ", f === Core.Intrinsics.sub_float)
println(f == Base.add_float, " ", f != Core.Intrinsics.sub_float, " ", f !== Base.sub_float)
println(typeof(f) === typeof(Core.Intrinsics.fptosi))
println(typeof((f, 2.0)))
# Calls through the value.
println(f(1.0, 2.0))
println(Base.sub_float(5.0, 2.0))
s = Core.Intrinsics.sqrt_llvm
println(s(2.0))
c = Core.Intrinsics.ceil_llvm
println(c(-0.5), " ", c(2.5))
t = Core.Intrinsics.fptosi
println(t(Int64, -2.7), " ", t(Int64, 1.0e18))
m = Core.Intrinsics.muladd_float
println(m(2.0, 3.0, 1.0))
g = Core.Intrinsics.fma_float
println(g(0.1, 10.0, -1.0))
println(Core.Intrinsics.bitcast(Int64, 1.0))
w = Core.Intrinsics.bitcast
println(w(Float64, 4611686018427387904))
println(Core.Intrinsics.lt_float(1.0, 2.0), " ", Core.Intrinsics.eq_float(0.0, -0.0))
# Through an argument, and by dispatch on the type.
apply2(op, a, b) = op(a, b)
println(apply2(Core.Intrinsics.mul_float, 1.5, 4.0))
println(apply2(+, 1, 2))
IF = typeof(Core.Intrinsics.add_float)
kind(x::IF) = "intrinsic"
kind(x::Function) = "function"
kind(x) = "other"
println(kind(f), " ", kind(+), " ", kind(1))
ops = (Core.Intrinsics.add_float, Core.Intrinsics.sub_float, Core.Intrinsics.div_float)
for op in ops
    println(op, " ", op(6.0, 3.0))
end
f + 1
