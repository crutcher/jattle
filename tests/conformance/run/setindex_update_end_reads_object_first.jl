# `a[end] op= v` (#2090, #2457): with `end` in an index, `a` is read first of all, before the index.
println(0)
a[(println("index"); end)] -= (println("value"); 2)
