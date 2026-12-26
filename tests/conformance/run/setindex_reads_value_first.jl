# `a[i] = v` (#2090, #2457) is `Base.setindex!(a, v, i)`, and 1.14 reads `v` first, then `a` and the
# index: so `v` prints before `a` is found undefined, and the index is never read.
println(0)
a[(println("index"); 1)] = (println("value"); 2)
