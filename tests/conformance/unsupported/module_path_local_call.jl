# A call through a local named `Core` or `Base` (#1859): Julia calls the local's property. Verne reads such a
# path's property, but a callee must be a name, so a call through one is refused.
# Lifted by: #2550
struct Fake
    Intrinsics
end
struct Ops
    add_float
end
function f()
    Core = Fake(Ops(+))
    Core.Intrinsics.add_float(1, 2)
end
println(f())
