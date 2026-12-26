# A local named `Base` hides the module (#2064, #1859): a path through it reads the local's property, here a
# struct's field, as Julia reads it.
struct Fake
    length
end
function f()
    Base = Fake(5)
    Base.length
end
println(f())
