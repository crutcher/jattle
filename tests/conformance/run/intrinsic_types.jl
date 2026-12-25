# `Core.IntrinsicFunction` and `Core.Builtin` (#1650), which Core doesn't export, so a program names them
# by their paths: printed and shown, in a tuple, `isa`, `===` with the type an intrinsic's value has, and
# dispatch on one bound to a global. A local `Base` doesn't hide Core.
println(Core.IntrinsicFunction)
println(Core.Builtin)
println(repr(Core.IntrinsicFunction))
println(repr(Core.Builtin))
println((Core.IntrinsicFunction, Core.Builtin))
f = Core.Intrinsics.add_float
println(f isa Core.IntrinsicFunction)
println(f isa Core.Builtin)
println(f isa Function)
println(typeof(f) === Core.IntrinsicFunction)
println((===) isa Core.Builtin)
println((===) isa Core.IntrinsicFunction)
println((+) isa Core.Builtin)
println(1.5 isa Core.Builtin)
println(Core.IntrinsicFunction === Core.Builtin)
T = Core.IntrinsicFunction
g(x::T) = 1
g(x) = 2
println(g(f), g(1.5), g(===))
let Base = 1
  println(Core.Builtin)
end
