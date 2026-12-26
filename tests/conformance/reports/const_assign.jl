# Assigning a constant global is Julia's error (#1867).
const a = 1
println(a)
a = 2
