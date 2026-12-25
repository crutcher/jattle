# `fptosi` out of range at top level (#1648): Julia's interpreter's C gives 0, compiled code gives
# `typemin(Int64)`, so Verne refuses it. In range, both give the same.
# Lifted by: #1858
println(Core.Intrinsics.fptosi(Int64, -2.7))
i = 0
while i < 1
  global i += 1
  println(Core.Intrinsics.fptosi(Int64, 1e300))
end
