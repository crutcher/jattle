# `Base.muladd_float` at top level (#1648): Julia's interpreter doesn't fuse it, compiled code does, so
# Verne refuses a call whose fused answer isn't the unfused one, and one with a NaN operand.
# Lifted by: #1858
println(Base.muladd_float(2.0, 3.0, 1.0))
println(Base.muladd_float(0.1, 10.0, -1.0))
