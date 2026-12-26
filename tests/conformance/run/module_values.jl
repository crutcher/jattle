# Modules as values (#2352): `Main`, `Base` and `Core` print as their names, `typeof` gives `Module`,
# `===` tells them apart, and each is reached from Base by name.
println(Main)
println(Base)
println(Core)
println(typeof(Main), " ", typeof(Base))
println(Module)
println(Main === Main, " ", Main === Base, " ", Base == Base, " ", Core !== Main)
println(Base.Core === Core, " ", Base.Main === Main, " ", Base.Base === Base)
println((Main, Base, Core))
println(repr(Core))
println(string(Main, "/", Base))
println(isa(Main, Module), " ", isa(1, Module))
m = Base
println(m)
is_core(x) = x === Core
println(is_core(Core), " ", is_core(Main))
