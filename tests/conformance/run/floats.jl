# Float64 printing (#289, #305): not supported yet, so a known difference.
println(0.1 + 0.2)
println(1.0, -0.0, 1e300 * 1e10)
