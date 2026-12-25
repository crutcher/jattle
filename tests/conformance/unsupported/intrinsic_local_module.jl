# A local named `Core` hides the module (#1595; #1859): Julia reads the local's properties, here fields of
# structs. Verne refuses `Core.Intrinsics.x` under such a local rather than call the intrinsic.
# Lifted by: #1859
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
