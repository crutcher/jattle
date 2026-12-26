# Reflection on a module (#2352): its globals read through `getproperty` (`M.x`), `getglobal`,
# `isdefined`, `isdefinedglobal` and `isconst`, and its name, full name and parent.
x = 1
const c = 3
global g
println(Main.x, " ", getglobal(Main, :x), " ", Main.Main.x, " ", Main.c)
println(getglobal(Main, :Base) === Base, " ", Main.Core === Core, " ", getglobal(Core, :Main) === Main)
println(Main.println === println, " ", Base.Int === Int, " ", Core.Int === Int, " ", Main.Int)
println(isdefined(Main, :x), " ", isdefined(Main, :g), " ", isdefined(Main, :zz), " ", isdefined(Main, :Core))
println(isdefined(Main, :println), " ", isdefined(Base, :println), " ", isdefined(Core, :Int))
println(isdefinedglobal(Main, :x), " ", isdefinedglobal(Main, :g), " ", isdefinedglobal(Base, :Int))
println(isconst(Main, :c), " ", isconst(Main, :x), " ", isconst(Main, :Base), " ", isconst(Main, :zz))
println(isconst(Main, :g), " ", isconst(Main, :println), " ", isconst(Base, :Int))
println(parentmodule(Main), " ", parentmodule(Base), " ", parentmodule(Core))
println(repr(nameof(Main)), " ", repr(nameof(Base)), " ", nameof(Core))
println(repr(fullname(Main)), " ", repr(fullname(Base)), " ", fullname(Core))
println(Base.Main === Main, " ", Core.Core === Core, " ", Base.Base === Base, " ", Core.Main)
m = Base
println(m.Core, " ", getglobal(m, :Main))
f() = Main.x + 1
println(f())
x = 5
println(f(), " ", getglobal(Main, :x))
