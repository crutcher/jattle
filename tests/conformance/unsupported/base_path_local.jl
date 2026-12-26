# A local named `Base` hides the module (#2064; #1859): Julia reads the local's property, here a struct's
# field. Verne refuses `Base.length` under such a local rather than read Base's function.
# Lifted by: #1859
struct Fake
    length
end
function f()
    Base = Fake(5)
    Base.length
end
println(f())
