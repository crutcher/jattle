# A global assigned before can't be declared constant (#1867).
x = 1
println(x)
const x = 2
