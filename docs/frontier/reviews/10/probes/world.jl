f() = 1
function g()
    a = f()
    @eval f() = 2
    b = f()
    c = Base.invokelatest(f)
    (a, b, c)
end
println(g())
h() = 0
for i in 1:2
    @eval h() = $i
    println(h())
end
const K = 1
k() = K
function gk()
    a = k()
    @eval const K = 2
    (a, k(), Base.invokelatest(k))
end
println(gk())
