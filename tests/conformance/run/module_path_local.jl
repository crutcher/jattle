# A local named `Core` or `Base` hides the module (#1859): a path through it reads the local's properties, as
# any local's dots do. A path through the other module still reads that module, and so does a path where the
# local isn't in scope.
struct Fake
    Intrinsics
    length
end
struct Ops
    add_float
    Builtin
end
function through_core()
    Core = Fake(Ops(5, 6), 7)
    (Core.Intrinsics.add_float, Core.Intrinsics.Builtin, Core.length)
end
println(through_core())
function through_base()
    Base = Fake(8, 9)
    (Base.length, Base.Intrinsics)
end
println(through_base())
function other_module()
    Core = 1
    (Base.add_float(1.0, 2.0), Base.length((1, 2)))
end
println(other_module())
function in_loop()
    t = 0
    for Core in (Fake(Ops(1, 0), 0), Fake(Ops(2, 0), 0))
        t += Core.Intrinsics.add_float
    end
    t
end
println(in_loop())
let Base = Fake(0, 11)
    println(Base.length)
end
println(Base.length((1, 2, 3)))
println(Core.Intrinsics.add_float(1.0, 2.0))
