# RFC 08 experiment piece 4: what Julia's type hashes are made of. Run in two sessions and compare.
struct P; x::Int; end
module A; struct P; x::Int; end; struct Q; end; end
module B; struct P; x::Int; end; end
show_h(label, v) = println(rpad(label, 22), " objectid=", objectid(v), " hash=", hash(v))
show_h("Symbol :abc", :abc)
show_h("String abc", "abc")
show_h("Int (type)", Int)
show_h("Vector{Int} (type)", Vector{Int})
show_h("Main.P (type)", P)
show_h("A.P (type)", A.P)
show_h("B.P (type)", B.P)
show_h("A.Q (type)", A.Q)
show_h("Main.P(1)", P(1))
show_h("A.P(1)", A.P(1))
show_h("A.Q()", A.Q())
show_h("(1, 2)", (1, 2))
show_h("1.5", 1.5)
show_h("typename(P).hash", Base.typename(P).hash)
show_h("typename(A.P).hash", Base.typename(A.P).hash)
println("A build_id ", Base.module_build_id(A), "  Main build_id ", Base.module_build_id(Main))
println(Dict(A.P(i) => i for i in 1:5))
println(Dict(P(i) => i for i in 1:5))
