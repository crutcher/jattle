# `+` of two nothings (#1675, #1457): a builtin's report lists Base's candidates when no argument meets
# any parameter but `Any`.
println(nothing + nothing)
