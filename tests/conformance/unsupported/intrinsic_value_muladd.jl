# `muladd_float` through its value (#1607): Julia's interpreter doesn't fuse it, compiled code does, so
# Verne refuses a call whose fused answer isn't the unfused one.
# Lifted by: #1858
m = Core.Intrinsics.muladd_float
println(m(2.0, 3.0, 1.0))
println(m(0.1, 10.0, -1.0))
