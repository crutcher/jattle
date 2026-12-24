# New candidates for bugs in Julia's `<:`, found while RFC 05 read subtype.c, each by an effect in plain code.
#   julia --startup-file=no new-bugs.jl          any version from 1.10; new-bugs.md explains them
# "lost": a value is in X but not in Union{X,Y}, since `X <: Y` is wrongly true and the union drops X.
# "RAN": code that knows an argument only by the type X runs a method on a value that its signature excludes.
# "missed": a call finds no method, though the argument is in the method's type for some `where` values.
const OUT = String[]
lost(name, v, X, Y) = push!(OUT, string(name, ": ", v isa X && !(v isa Union{X,Y}) ? "LOST" : "ok"))
missed(name, f, v) = push!(OUT, string(name, ": ", hasmethod(f, Tuple{typeof(v)}) ? "ok" : "MISSED"))

# 1. scope #1137 (subtype.c:2022-2027): S must be one concrete type, but the check is skipped
lost("scope", ((Ref{Number}(1), 1, 2.0),), Tuple{(Tuple{Ref{T},T,T} where T<:Number)}, Tuple{Tuple{Ref,S,S}} where S)
# 2. offset #1138 (2341-2345, 1343-1345, 1395-1397): the lengths N+1 and N are both recorded as M
lost("offset", ((1, 1), (1,)), Tuple{Tuple{Int,Vararg{Int,N}},Tuple{Vararg{Int,N}}} where N, Tuple{Tuple{Vararg{Int,M}},Tuple{Vararg{Int,M}}} where M)
# 3. any length #1139 (2300-2307): "some length" is recorded as the type `Any`, which Val{Any} then equals
lost("any length", ((1, 2), Val(Any)), Tuple{Tuple{Vararg{Int}},Val{Any}}, Tuple{Tuple{Vararg{Int,N}},Val{N}} where N)
# 4. type leaf #1140 (1478-1479): Type{X} counts as concrete, though X can be spelled as a DataType and as a UnionAll
g(::T, ::T) where T = 1
let X = Vector{Int}, X2 = Vector{S} where Int<:S<:Int
    push!(OUT, string("type leaf: ", hasmethod(g, Tuple{Type{X},Type{X}}) && X2 isa Type{X} && !applicable(g, X, X2) ? "CLAIMED" : "ok"))
end
# 5. identity #1141 (2047, 2077): the answer depends on whether equal bounds are one object
f5(::Ref{Ref{S}}) where S = 1
missed("identity", f5, Base.RefValue{Ref{Ref{W}} where Union{Int,String}<:W<:Union{Int,String}}())
# 6. spelling #1142 (2071-2080): S = Vector{<:AbstractFloat} fits, but the parameter was spelled with its `where` outside
f6(::Ref{Tuple{S}}) where S = 1
missed("spelling", f6, Base.RefValue{Tuple{Vector{T}} where T<:AbstractFloat}())
# 7. four choices #1143 (3402-3437): the search stops trying right choices at the fourth member on the left
struct D{A,B} end; struct E1 end; struct E2 end; struct Z{A} end
f7(::Ref{R}) where {T,S,R<:Union{D{T,Int},D{Int,S},E1,E2,Z{T}}} = 1
missed("four choices", f7, Base.RefValue{Union{D{Int,Int},E1,E2,Z{String}}}())
# 8. unchanged #1145 (1058-1089, 3450-3453): the untried member of a union is dropped, since no bound changed
f8(::Ref{<:Tuple{Ref{R},Ref{Union{Tuple{S,S} where S<:R,Tuple{S,P} where {S<:R,P<:R}}}} where R}) = 1
missed("unchanged", f8, Base.RefValue{Tuple{Ref{T},Ref{Tuple{T,T}}} where T}())
# 9. concrete flag #1144 (470-478, 575-583, 2015-2026): a flag set in a failed branch survives backtracking
f9(::Ref{<:Ref{Union{Tuple{(Tuple{S,S} where S<:R),Ref{R},Int},Tuple{Tuple{R,R},Ref{R},Integer}}} where R}) = 1
missed("concrete flag", f9, Base.RefValue{Ref{Tuple{Tuple{T,T},Ref{T},Integer}} where T}())
# 10. order #1146 (1998-2000): a union bound is split only for a variable declared innermost
f10(::Ref{<:Union{Tuple{Int,Int,Ref},Tuple{String,String,Ref}}}) = 1
missed("order", f10, Base.RefValue{Tuple{T,T,Ref{S}} where {T<:Union{Int,String},S}}())
# 11. 32 members #1147 (2890, 2911-2913): the kind cover reads only the first 32 members of a union
f11(::Ref{<:Union{Val{1},Val{2},Val{3},Val{4},Val{5},Val{6},Val{7},Val{8},Val{9},Val{10},Val{11},Val{12},Val{13},Val{14},Val{15},Val{16},
    Val{17},Val{18},Val{19},Val{20},Val{21},Val{22},Val{23},Val{24},Val{25},Val{26},Val{27},Val{28},Val{29},Val{30},Val{31},DataType,UnionAll}}) = 1
missed("32 members", f11, Base.RefValue{Type{Int}}())
# 12. throws #1148 (jltypes.c:1780-1786 from subtype.c:2093-2095): `<:` raises an error instead of answering
struct Q{A<:Integer} end
push!(OUT, string("throws: ", try (Tuple{(Tuple{Q{T}} where String<:T<:String)}) <: (Tuple{Tuple{S}} where S); "ok" catch err; uppercase(string(typeof(err))) end))
# 13. history #1151 (dispatch, not `<:`): what T is depends on which call came first
f13(::Tuple{Vararg{T}}...) where {T<:Real} = T
val(f, a...) = try f(a...) catch err; err isa UndefVarError ? :undefined : rethrow() end
let fresh = val(f13, (), ()); val(f13, (), (1,), ())
    push!(OUT, string("history: ", fresh, " ", val(f13, (), (), ()) === fresh ? "ok" : "then $(val(f13, (), (), ()))"))
end
# What a wrong yes does to compiled code: `v` is outside the method's signature, but the caller knows only that it is an X
@noinline through(f, r) = try f(r[]) catch err; typeof(err) end
ran(name, f, v, X) = push!(OUT, string(name, " through a Ref: ", applicable(f, v) ? "?" : (a = through(f, Ref{X}(v)); a === MethodError ? "ok" : "RAN $a")))
h1(::Tuple{Ref,S,S}) where S = 1
ran("scope", h1, (Ref{Number}(1), 1, 2.0), Tuple{Ref{T},T,T} where T<:Number)
h2(::Tuple{Tuple{Vararg{Int,M}},Tuple{Vararg{Int,M}}}) where M = 1
ran("offset", h2, ((1, 1), (1,)), Tuple{Tuple{Int,Vararg{Int,N}},Tuple{Vararg{Int,N}}} where N)
h3(::Tuple{Tuple{Vararg{Int,N}},Val{N}}) where N = N
ran("any length", h3, ((1, 2), Val(Any)), Tuple{Tuple{Vararg{Int}},Val{Any}})
h4(::Union{Tuple{Union{Int,String},String}, Tuple{Int,T} where T}) = 1       # 540 with a variable in one member
ran("540", h4, ("a", 1), Tuple{Union{Int,String},Union{Int,String}})
println(rpad(VERSION, 18), join(OUT, "  "))
flush(stdout)
# The last two end the process. Run each with its name as the argument.
# 14. crash #1150: a match whose declared bounds nothing satisfies.
if ARGS == ["crash"]
    f14(::Union{Type{T},T}...) where {Type{Int}<:T<:Int} = 1
    println("crash: ", f14(Int, Int, 1))
end
# 15. counter #1149 (48-60, 286-345): the 16-bit counter of choices wraps when one pass meets 32,768 unions on the left, and the
# search writes outside its stack.
struct C{I,S} end
const ONE_LAST = Tuple{Vararg{C{I,T} where I}} where T
if ARGS == ["counter"]
    many = Tuple{(Union{C{2i-1,Int},C{2i,Int}} for i in 1:33_000)..., C{0,String}}
    for _ in 1:3; println("counter: ", many <: ONE_LAST); flush(stdout); GC.gc(); end
end
