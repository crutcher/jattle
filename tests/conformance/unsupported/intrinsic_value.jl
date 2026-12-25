# An intrinsic as a value (#1595): Verne calls `Core.Intrinsics.x` by its name, but has no function value
# for it yet (Julia's is a `Core.IntrinsicFunction`, printed `Core.Intrinsics.add_float`).
println(Core.Intrinsics.add_float(1.0, 2.0))
println(typeof(Core.Intrinsics.add_float))
