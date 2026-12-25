# Methods on `Core.IntrinsicFunction` and `Core.Builtin` (#1650), written by their paths: the most
# specific one runs, a struct's field may be typed by one, and a value of no method's type ends in
# Julia's MethodError.
kind(x::Core.IntrinsicFunction) = "intrinsic"
kind(x::Core.Builtin) = "builtin"
kind(x::Function) = "function"
kind(x) = "other"
println(kind(Core.Intrinsics.add_float))
println(kind(===))
println(kind(println))
println(kind(1.5))
both(f::Core.IntrinsicFunction, g::Core.Builtin) = f(1.0, 2.0)
println(both(Core.Intrinsics.add_float, Core.Intrinsics.mul_float))
struct Holder
  f::Core.Builtin
end
g = Holder(Core.Intrinsics.sub_float).f
println(g(5.0, 2.0))
just(x::Core.IntrinsicFunction) = 1
just(1.5)
