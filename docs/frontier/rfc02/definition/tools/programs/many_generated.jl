# What a generator sees, and what is refused while it runs. In a file of their own, since Julia's lowerer runs in them: up to 100,000 moves, and more.
Z(f) = try; f(); catch e; e isa ErrorException ? Symbol(e.msg) : typeof(e); end
@generated g1(x) = ccall(:jl_is_in_pure_context, Int8, ()) != 0 ? :(x + 1) : :(x + 2)
t001() = g1(3), ccall(:jl_is_in_pure_context, Int8, ())
@generated g3(x) = (w = Base.get_world_counter(); w == typemax(UInt) ? :(:max) : :(:other))
t002() = g3(1), g3(1.5), Base.get_world_counter() == typemax(UInt)
@generated g5(x) = error("no code for $x")
t003() = Z(() -> g5(1)), ccall(:jl_is_in_pure_context, Int8, ())
@generated g6(x) = :(ccall(:jl_is_in_pure_context, Int8, ()), x)
t004() = g6(1)
@generated g7(x) = (g1(1); ccall(:jl_is_in_pure_context, Int8, ()) != 0 ? :(1) : :(2))
t005() = g7(1)
t006() = Z(() -> ccall(:jl_check_top_level_effect, Cvoid, (Any, Cstring), Main, "eval"))
