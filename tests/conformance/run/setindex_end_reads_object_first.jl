# `a[end] = v` (#2090, #2457): with `end` or `begin` in an index, 1.14 reads `a` first of all, to take
# its `lastindex`, so an undefined `a` is found before `v` or the index prints.
println(0)
a[(println("index"); end)] = (println("value"); 2)
