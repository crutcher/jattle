# #918: broadcasting with a type among the arguments (RFC 06, Evidence and Proposal 2). 1.14 infers the
# wrong element type: the result is too wide, too narrow, or the broadcast throws. Held-out: neither the
# 152 cases, the 200 nor the 1,200 broadcast with a type as an argument. Compare 1.13.5, rc1, and rc1 with one
# or both of #918's changes (-L broadcast_types_918.jl, then -L broadcast_types_918b.jl):
#   JULIA --startup-file=no broadcast_types.jl          expected/broadcast_types.txt
struct S{T}; t::T; x::Int; end
out(f) = try r = f(); string(repr(r), "  ::", typeof(r)) catch e; first(split(replace(sprint(showerror, e), r"\n\s*" => " "), "The function")) end
show1(label, f) = println(rpad(label, 42), first(out(f), 110))

println("Julia ", VERSION)
println("-- a type is an argument of the broadcast")
show1("S.(Int, [1, 2])", () -> S.(Int, [1, 2]))
show1("S.(Int, Int[])", () -> S.(Int, Int[]))
show1("tuple.(Int, Int[])", () -> tuple.(Int, Int[]))
show1("tuple.(Int, [1])", () -> tuple.(Int, [1]))
show1("Pair.(Int, Int[])", () -> Pair.(Int, Int[]))
show1("Int[] .=> Int", () -> Int[] .=> Int)
show1("[1] .=> Int", () -> [1] .=> Int)
show1("((x, y) -> y).(Int[], Int)", () -> ((x, y) -> y).(Int[], Int))
show1("((x, y) -> y).([1], Int)", () -> ((x, y) -> y).([1], Int))
show1("push!(((x, y) -> y).([1], Int), Float64)", () -> push!(((x, y) -> y).([1], Int), Float64))
show1("((x, y) -> [y]).([1], Int)", () -> ((x, y) -> [y]).([1], Int))
show1("((x, y) -> Ref(y)).([1], Int)", () -> ((x, y) -> Ref(y)).([1], Int))
show1("ifelse.([true, false], Int, nothing)", () -> ifelse.([true, false], Int, nothing))
show1("map of the same", () -> map(b -> ifelse(b, Int, nothing), [true, false]))
println("-- a type is an argument, and the result holds no type")
show1("convert.(Float64, Int[])", () -> convert.(Float64, Int[]))
show1("round.(Int, Float64[])", () -> round.(Int, Float64[]))
show1("parse.(Int, String[])", () -> parse.(Int, String[]))
show1("isa.(Int[], Int)", () -> isa.(Int[], Int))
show1("convert.(Float64, [1])", () -> convert.(Float64, [1]))
println("-- the type is the function, or a constant in its body")
show1("Float64.(Int[])", () -> Float64.(Int[]))
show1("(x -> (Int, x)).(Int[])", () -> (x -> (Int, x)).(Int[]))
show1("[(Int, x) for x in Int[]]", () -> [(Int, x) for x in Int[]])
show1("typeof.(Int[])", () -> typeof.(Int[]))
println("-- the type comes from an array's element type: #918's second change is for these")
show1("map(identity, Type{Int}[])", () -> map(identity, Type{Int}[]))
show1("[(t, 1) for t in Type{Int}[]]", () -> [(t, 1) for t in Type{Int}[]])
show1("identity.(Type{Int}[])", () -> identity.(Type{Int}[]))
show1("map(identity, Type{Int}[Int])", () -> map(identity, Type{Int}[Int]))
println("-- what inference answers")
show1("promote_op(tuple, Type{Int}, Int)", () -> Base.promote_op(tuple, Type{Int}, Int))
show1("promote_typejoin_union of it", () -> Base.promote_typejoin_union(Base.promote_op(tuple, Type{Int}, Int)))
