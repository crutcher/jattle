# The only handle is an argument on its way, then a returned value on its way.
mutable struct M
    x
end
make(n) = (M(0); M(n))
pass(m) = (M(1); m)
read(m) = (M(2); M(3); m.x)
println(read(pass(pass(make(42)))))
