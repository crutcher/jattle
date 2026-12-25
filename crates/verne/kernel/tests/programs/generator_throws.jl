why(f) = try f() catch e; while e isa LoadError; print("LoadError>"); e = e.error; end; typeof(e); end
println(why(() -> ntuple(identity, Val(1:2))))
@generated g1(x) = error("no")
println(why(() -> g1(1)))
@generated g2(::Val{N}) where N = N isa Int ? :(1) : throw(ArgumentError("n"))
println(why(() -> g2(Val(:a))), " ", why(() -> g2(Val(1))))
k(::Val{N}) where N = (N::Int; if @generated; :($(N + 1)); else N; end)
println(why(() -> k(Val(:a))), " ", why(() -> k(Val(4))))
function two(x) if @generated; error("gen $x"); else; (x, length(current_exceptions())); end; end
println(why(() -> two(1)), " ", two(2), " ", two(2), " ", two(3.0), " ", Base.infer_return_type(two, (Int,)))
try; error("a"); catch; println(two(:x)); end
