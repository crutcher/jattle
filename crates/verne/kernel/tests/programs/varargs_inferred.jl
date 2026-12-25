f(x...) = x; g = (x...) -> x; h(a, b::Int...) = b; k(a) = a
for (q, t) in ((f, (Int, Int)), (g, (Int, Int)), (h, (Int, Int, Int)), (h, (Int,)), (k, (Int,)))
    println(Base.infer_return_type(q, t)); c = Base.uncompressed_ast(first(methods(q))); println(c.isva, " ", c.nargs, " ", code_lowered(q, t)[1].isva, " ", first(methods(q)).isva)
end
struct V; end; (::V)(a, r...) = r; m(a::T, b::T, r::Vararg{T,2}) where T = r; n(; k...) = k; o(x...; y = 1) = (x, y); @generated p(x...) = :(x)
for (q, t) in ((f, (Int,)), (f, ()), (g, (Int,)), (V(), (Int, Float64)), (m, (Int, Int, Int, Int)), (n, ()), (o, (Int,)), (o, (Int, String)), (p, (Int,)), (p, (Int, Char)), (f, (Vararg{Int},)))
    println(Base.infer_return_type(q, t), " ", Base.return_types(q, t), " ", code_lowered(q, t)[1].nargs)
end
println(typeof([f(x) for x in Int[]]), typeof(map(x -> f(x, x), Int[])), typeof([(y...,) for y in Tuple{Int,Int}[]]), typeof(map((a...) -> a, Int[], Char[])))
