# #930: the type parameter a constructor binds from a type-valued field depends on whether the compiler
# inferred the call (RFC 06, Evidence: channels outside Base's inference sites). No collection, no `_return_type`: `infer`
# never sees it. #944 is a second one, in dispatch. Run under the default mode, -O1, -O0 and --compile=min:
# expected/sparam.txt.
struct S1{T}; t::T; end
struct H; t::Type{Int}; end
show1(label, f) = println(rpad(label, 52), try f() catch e; "throws " * first(split(replace(sprint(showerror, e), r"\n\s*" => " "), "The function")) end)
barrier(f, xs...) = Base.inferencebarrier(f)(xs...)

println("Julia ", VERSION)
v = Type{Int}[Int]
f(v) = S1(v[1]); g() = S1(Int); h(x) = S1(x); k(x::Type{Int}) = S1(x); m(h) = S1(h.t); n(x) = S1(typeof(x))
println("-- the compiler knows the argument only as Type{Int}")
show1("f(v) = S1(v[1]), v = Type{Int}[Int]", () -> typeof(f(v)))
show1("m(h) = S1(h.t), h.t::Type{Int}", () -> typeof(m(H(Int))))
show1("map(S1, v)", () -> typeof(map(S1, v)))
show1("[S1(t) for t in v]", () -> typeof([S1(t) for t in v]))
show1("S1.(v)", () -> typeof(S1.(v)))
show1("Some(v[1]) in a function", () -> typeof((v -> Some(v[1]))(v)))
show1("Ref(v[1]) in a function", () -> typeof((v -> Ref(v[1]))(v)))
show1("v[1] => 1 in a function", () -> typeof((v -> v[1] => 1)(v)))
show1("(v[1], 1) in a function", () -> typeof((v -> (v[1], 1))(v)))
show1("(a = v[1],) in a function", () -> typeof((v -> (a = v[1],))(v)))
show1("[h.t] in a function, h.t::Type{Int}", () -> typeof((h -> [h.t])(H(Int))))
show1("Ref(h.t) in a function", () -> typeof((h -> Ref(h.t))(H(Int))))
show1("Set((v[1],)) in a function", () -> typeof((v -> Set((v[1],)))(v)))
show1("[v[1], v[1]] in a function", () -> typeof((v -> [v[1], v[1]])(v)))
show1("fill(v[1], 1) in a function", () -> typeof((v -> fill(v[1], 1))(v)))
show1("[v[1]] at top level", () -> eval(:(typeof([v[1]]))))
show1("[v[1]] in a function", () -> typeof((v -> [v[1]])(v)))
println("-- the compiler knows the type itself, or nothing")
show1("S1(Int) at top level", () -> typeof(S1(Int)))
show1("g() = S1(Int)", () -> typeof(g()))
show1("h(Int), h(x) = S1(x)", () -> typeof(h(Int)))
show1("k(Int), k(x::Type{Int}) = S1(x)", () -> typeof(k(Int)))
show1("n(1), n(x) = S1(typeof(x))", () -> typeof(n(1)))
show1("f(Any[Int])", () -> typeof(f(Any[Int])))
show1("f(DataType[Int])", () -> typeof(f(DataType[Int])))
show1("S1(Int) through a barrier", () -> typeof(barrier(S1, Int)))
println("-- a method sees the difference")
d(::S1{DataType}) = "S1{DataType}"; d(::S1) = "another S1"
show1("d(f(v))", () -> d(f(v)))
show1("d(S1(Int) through a barrier)", () -> d(barrier(S1, Int)))
println("-- #944: a type parameter bounded by another, called with a type")
g1(x::S) where {T, S<:T} = (S, T); g2(x::S) where {T, S<:T} = T[x]
show1("g1(Int), g1(x::S) where {T, S<:T} = (S, T)", () -> g1(Int))
show1("S <: T there", () -> <:(g1(Int)...))
show1("g2(Int), g2(x::S) where {T, S<:T} = T[x]", () -> typeof(g2(Int)))
