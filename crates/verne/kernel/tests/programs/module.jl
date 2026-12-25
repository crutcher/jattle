m = Module(:J); println(m, " ", nameof(m), " ", parentmodule(m), " ", names(m), " ", names(m; all=true), " ", isdefined(m, :sin), isdefined(m, :J))
Core.eval(m, :(q = 1)); println(m.q, " ", names(m; all=true)); Core.eval(m, :(f(x) = x + q)); println(m.f(2), m.f)
n = Module(); println(n, " ", names(n)); println(Core.eval(n, :(map(abs, [-1])))); 
println(ccall(:jl_get_module_edition, UInt32, (Any,), m), " ", ccall(:jl_get_module_edition, UInt32, (Any,), Main)); println(try Core.eval(m, :(include("x"))) catch e; e; end)
o = Module(:O, false); println(isdefined(o, :sin), isdefined(o, :Int), " ", Core.eval(o, :(Int)), try Core.eval(o, :(1 + 1)) catch e; e; end)
println(Base.PkgId(m), " ", Base.moduleroot(m), " ", fullname(m), " ", pathof(m), " ", m === Module(:J))
