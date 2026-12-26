# `a[i] = v` in a local scope (#2090, #2457): `v`, then `a` (a local), then the index, an undefined global.
function f()
    a = (1, 2)
    a[i] = (println("value"); 3)
end
println(0)
f()
