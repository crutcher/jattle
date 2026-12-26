# A local named `Core` hides the module (#1595, #1859): a path through it reads the local's properties, here
# fields of structs, as Julia reads them.
struct Fake
    Intrinsics
end
struct Ops
    add_float
end
function f()
    Core = Fake(Ops(5))
    Core.Intrinsics.add_float
end
println(f())
