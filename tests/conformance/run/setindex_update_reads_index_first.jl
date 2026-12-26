# `a[i] op= v` (#2090, #2457): the index, an expression, is evaluated first and once; then `a[i] op v`,
# whose `getindex` reads `a`, here undefined, before `v` is evaluated.
println(0)
a[(println("index"); 1)] += (println("value"); 2)
