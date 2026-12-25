# What two red teams found: programs at the edge, where the definition once gave another answer than Julia without a word.
mutable struct M; n::Int; const c::Int; s::Any; M(n) = new(n, 2 * n); end
struct W2; a::Int8; b::Tuple{Int8, Any}; end
struct U3; a::Union{Int32, Nothing}; b::Int8; end
struct P{T}; x::T; y::T; end
g71::Int = 5
h72(::Vector{Union{S, T}}) where {S, T} = 1
h72(::Vector{Union{A, B}}) where {A, B} = 2
S(x) = Tuple(codeunits(x))
E(f) = try; f(); catch e; typeof(e); end
t001() = Vector{Union{Int, Nothing}}(undef, 2)[1]
t002() = isassigned(Vector{Union{Int, Nothing}}(undef, 2), 1), isassigned(Vector{Any}(undef, 2), 1)
# the first asked at run time: compiled, rc1 answers true (DECISIONS.md, last table)
t003() = L(isdefinedglobal, Main, :sin, false), isdefinedglobal(Main, :sin), isdefinedglobal(Main, :g71, false)
t004() = E(() -> Core.getglobal(Main, :g71, :not_atomic)), E(() -> Core.setglobal!(Main, :g71, 6, :not_atomic))
t005() = E(() -> getfield((1, 2), 0x01)), E(() -> getfield((1, 2), Int32(1))), E(() -> getfield((1, 2), true))
t006() = E(() -> Core.Intrinsics.add_int(1, 0x01)), E(() -> Core.Intrinsics.slt_int(1, 0x01)), E(() -> Core.Intrinsics.and_int(true, 1))
t007() = E(() -> Core.bitcast(UInt8, 300)), E(() -> Core.bitcast(Int, 0x01)), E(() -> Core.bitcast(Float64, 1))
t008() = Core.bitcast(Bool, 0x02), Core.bitcast(Bool, 0x03), Core.bitcast(UInt8, true)
t009() = E(rethrow)
t010() = (v = [1, 2, 3]; GC.@preserve v (p = pointer(v); unsafe_load(Ptr{Int}(UInt(p) + 8))))
t011() = E(() -> fieldoffset(P{Int}, 3)), fieldoffset(P{Int}, 2)
t012() = (m = Memory{Int}(undef, 1); m[1] = 5; r = memoryref(m, 1); Core.memoryrefunset!(r, :not_atomic, true); m[1])
t013() = (v = Union{Int32, Nothing}[Int32(7), nothing]; GC.@preserve v (p = Ptr{UInt8}(pointer(v)); (unsafe_load(p), unsafe_load(p, 9), unsafe_load(p, 10))))
t014() = sizeof(W2), sizeof(U3), fieldoffset(W2, 2), fieldoffset(U3, 2)
t015() = (a = GC.enable(false); b = GC.enable(true); c = GC.enable(true); (a, b, c))
t016() = (r = Ref{Int64}(-1); Base.gc_bytes(r); r[] >= 0)
t017() = E(() -> Symbol("a\0b")), Symbol("a", 1)
t018() = E(() -> ccall((:strlen, "nosuchlib"), Csize_t, (Cstring,), "abc"))
t019() = length(methods(h72).ms) isa Int, h72(Union{Int, String}[1])
t020() = (m = which(h72, (Vector{Union{Int, String}},)); (m.name, m.nargs, m.isva, nameof(m.module)))
t021() = (r = Ref(U3(Int32(3), Int8(4))); GC.@preserve r (p = Ptr{UInt8}(pointer_from_objref(r)); (unsafe_load(p), unsafe_load(p, 5), unsafe_load(p, 6))))
t022() = E(() -> Core.Intrinsics.not_int(1.5)), E(() -> Core.Intrinsics.sext_int(Int8, 1)), E(() -> Core.Intrinsics.trunc_int(Int64, 0x01))
t023() = E(() -> isdefined(1, 1.5)), E(() -> nfields(1, 2)), E(() -> Core.sizeof(Any)), E(() -> tuple()[1])
t024() = E(() -> setfield!(M(1), :c, 3)), E(() -> setfield!((1, 2), 1, 3)), E(() -> setfield!(M(1), :n, 1.5)), E(() -> M(1).s)
t025() = E(() -> Array{Int, 1, 2}), E(() -> Rational{String}), E(() -> Array{Int, "a"}), E(() -> Union{1})
t026() = (x = Ref(1.0); GC.@preserve x (p = Ptr{Int}(pointer_from_objref(x)); unsafe_store!(p, 0)); x[] === 0.0)
t027() = (try; Rational{String}; catch e; (e.func, S(e.context), e.expected isa TypeVar, e.got); end)
t028() = (try; Array{Int, 1, 2}; catch e; S(e.msg); end)
t029() = E(() -> Core._apply_iterate(iterate, +, 1:3, nothing)), E(() -> throw(1)), E(() -> Core.throw_methoderror(sin))
t030() = E(() -> typeassert(1, 2)), E(() -> isa(1, 2)), E(() -> Core.ifelse(1, 2, 3)), E(() -> (1 ? 2 : 3))
t031() = E(() -> Core.apply_type(Vector)), E(() -> Core.svec(1)[2]), E(() -> Core._svec_ref(Core.svec(1), 2))
t032() = E(() -> Vector{Int}(undef, -1)), E(() -> Memory{Int}(undef, -1)), E(() -> memoryref(Memory{Int}(undef, 2), 4)), E(() -> memoryref(Memory{Int}(undef, 2), 3)[])
t033() = E(() -> fieldtype(P{Int}, 3)), E(() -> fieldtype(Int, 1)), fieldtype(P, 1), E(() -> fieldtype(Union{P{Int}, Ref{Int}}, 1))
t034() = (Core.Intrinsics.shl_int(1, 64), Core.Intrinsics.ashr_int(-1, 200), Core.Intrinsics.lshr_int(-1, 64), 1 << 64, -1 >> 200)
t035() = E(() -> div(typemin(Int), -1)), E(() -> div(1, 0)), E(() -> rem(1, 0)), rem(typemin(Int), -1), E(() -> Core.checked_neg(typemin(Int)))
# memory from C
struct P36; x::Float64; y::Int32; end
t036() = (p = Libc.malloc(16); q = Ptr{Int}(p); unsafe_store!(q, 5); unsafe_store!(q, 7, 2); r = (unsafe_load(q), unsafe_load(q, 2)); Libc.free(p); r)
t037() = (p = Ptr{UInt8}(Libc.calloc(4, 2)); z = sum(unsafe_load(p, i) for i in 1:8); unsafe_store!(p, 0x41); p = Ptr{UInt8}(Libc.realloc(p, 16)); s = unsafe_string(p, 1); Libc.free(p); (z, s == "A"))
t038() = (p = Ptr{Int32}(Libc.malloc(12)); a = unsafe_wrap(Array, p, 3); fill!(a, Int32(7)); a[2] = 9; s = (sum(a), unsafe_load(p, 2)); Libc.free(p); s)
t039() = (p = Ptr{P36}(Libc.malloc(2 * sizeof(P36))); unsafe_store!(p, P36(1.5, 2), 2); v = unsafe_load(p, 2); w = unsafe_load(Ptr{Int32}(p), 7); Libc.free(p); (v.x, v.y, w, p == C_NULL, Libc.malloc(typemax(Int)) == C_NULL))
t040() = (p = Ptr{Int}(Libc.malloc(48)); a = unsafe_wrap(Array, p, (2, 3)); for i in 1:6; a[i] = i * i; end; s = (size(a), a[2, 3], unsafe_load(p, 6), length(unsafe_wrap(Array, p, 0))); Libc.free(p); s)
t041() = (p = Ptr{Int}(Libc.malloc(16)); (E(() -> unsafe_wrap(Array, p + 1, 1)), E(() -> unsafe_wrap(Array, p, -1)), E(() -> unsafe_wrap(Array, Ptr{Union{Int8,Float64}}(p), 1)), E(() -> unsafe_wrap(Array, p, (2, -1)))))
# types that rc1 has rules of their own for
K42(x) = Core.TypeEq <: x, DataType <: x, UnionAll <: x, Core.TypeofBottom <: x
t042() = K42(Type{Type{T}} where T), K42(Type{Type{T}} where T<:Integer), K42(Type{Type{T}} where T>:Int), K42(Type{Type{Int}}), K42(Type{T} where T)
t043() = Tuple{Core.TypeEq,Int} <: (Tuple{Type{Type{T}},T} where T), Tuple{Int,Core.TypeEq} <: (Tuple{T,Type{Type{T}}} where T), Tuple{Core.TypeEq,Core.TypeEq} <: (Tuple{Type{Type{T}},Type{Type{T}}} where T)
f44(d, A::AbstractArray{T}...) where T = @isdefined(T)
g44(d, A::AbstractArray{T}...) where T = T
t044() = f44(1), f44(1, [1]), g44(1, [1]), E(() -> g44(1))
# static parameters that nothing determines
f451(A::AbstractArray{T}...) where {Int<:T<:Int} = @isdefined(T)
g451(A::AbstractArray{T}...) where {Int<:T<:Int} = T
f452(x::T, y::Vector{S}...) where {T, S<:T} = (@isdefined(S), T)
f453(x::Type{<:Vector{T}}) where T = @isdefined(T)
f454(x::Union{T, Int}) where T = @isdefined(T)
g454(x::Union{T, Int}) where T = T
f455(x::Union{Nothing, Vector{T}}) where T = @isdefined(T)
f456(x::Tuple{Vararg{T}}) where T = @isdefined(T)
f457(x::Tuple{Vararg{T, N}}) where {T, N} = (@isdefined(T), @isdefined(N), N)
f458(x::NTuple{N, T}, y::T...) where {N, T} = (@isdefined(T), N)
t045() = f451(), E(() -> g451()), f451([1])
t046() = f452(1), f452(1, [2])
t047() = f453(Vector{Int}), f453(Union{}), f453(Vector{Any})
t048() = f454(1), f454("a"), E(() -> g454(1)), g454(1.5)
t049() = f455(nothing), f455([1])
t050() = f456(()), f456((1,)), f456((1, 2))
t051() = f457(()), f457((1, 2)), f458(()), f458((1, 2), 3)
# a finalizer that waits; a task with a thread before it begins; types with one value; `invoke` of what has no methods
mutable struct M52; n::Int; end
t052() = (m = M52(1); finalizer(x -> (yield(); x.n = 9), m); finalize(m); m.n)
t053() = (t = @task 1; a = Threads.threadid(t); ccall(:jl_set_task_tid, Cint, (Any, Cint), t, 0); (a, Threads.threadid(t), istaskstarted(t)))
t054() = (s = String(gensym("")); u = String(gensym("a")); (startswith(s, "###"), startswith(u, "##a#"), startswith(String(gensym()), "###")))
struct W55; x::Nothing; y::Tuple{}; end
t055() = Base.issingletontype(W55), isdefined(W55, :instance), W55.instance === W55(nothing, ()), isdefined(Some{Nothing}, :instance), isdefined(M52, :instance), isdefined(Tuple{Nothing,Int}, :instance), Core.TypeofBottom.instance === Union{}
L(f, xs...) = Base.invokelatest(f, xs...)
t056() = L(invoke, tuple, Tuple{Int}, 1), L(invoke, isa, Tuple{Int,DataType}, 1, Int), E(() -> L(invoke, identity, Any, 1)), E(() -> L(invoke, tuple, Tuple{Int}, 1.5)), E(() -> L(invoke, identity, Tuple{Int,Int}, 1, 2))
t057() = E(() -> L(Core.compilerbarrier, :bad, 1)), E(() -> L(Core.invoke_in_world, 5, identity, 1)), E(() -> L(Core._task, identity, -1)), E(() -> L(Core.memoryrefoffset, 1)), E(() -> L(Core.define_method, Main, :f57, 1, 1))

# vectors and memories whose elements are small unions: a reference into them holds a number and no pointer
t058() = (v = Union{Int,Missing}[1, missing]; push!(v, 3); (length(v), v[1], v[2] === missing, v[3]))
t059() = (v = Union{Int,Missing}[1, missing]; w = copy(v); w[1] = 5; (v[1], w[1], w[2] === missing))
t060() = (v = Union{Nothing,Float64}[1.5, nothing]; append!(v, [nothing, 2.5]); (length(v), v[4], v[3] === nothing))
t061() = (v = [1, missing, 3]; (sum(skipmissing(v)), eltype(v)))
t062() = (m = Memory{Union{Int8,Nothing}}(undef, 3); m[1] = nothing; m[2] = Int8(5); m[3] = Int8(7); n = copy(m); (n[1] === nothing, n[2], n[3]))
t063() = (v = Union{Int,Missing}[1, missing, 3, missing]; deleteat!(v, 1); insert!(v, 2, 9); pop!(v); (length(v), v[1] === missing, v[2], v[3]))
t064() = (v = Vector{Union{Int8,Int16}}(undef, 2); v[1] = Int8(3); v[2] = Int16(300); w = [v; Int8(1)]; (w[2], typeof(w[2]), typeof(w[3])))
t065() = (v = Union{Int,Missing}[1, missing, 3]; resize!(v, 5); v[5] = 7; empty!(v); push!(v, missing); (length(v), v[1] === missing))
t066() = (v = Union{Int,Missing}[missing, 2]; w = collect(reverse(v)); (w[1], w[2] === missing, any(ismissing, w), coalesce(v[1], 0)))
# the shown names of nameless functions, and an inner function
t067() = nameof(x -> x)
t068() = (h(y) = y; (nameof(h), h(3)))
t069() = (f = (x -> y -> x + y); (nameof(f(1)), f(1)(2)))

# tuples of open length: an N can stand for one such length, once, and not from inside an invariant place
const V70 = Tuple{Vararg{Int}}
t070() = Tuple{V70,V70} <: (Tuple{NTuple{N,Int},NTuple{N,Int}} where N), Tuple{Vararg{V70}} <: (Tuple{Vararg{NTuple{N,Int}}} where N), Tuple{V70} <: (Tuple{S} where {N,S<:NTuple{N,Int}}), Tuple{V70,Int} <: (Tuple{S,Int} where {N,S<:NTuple{N,Int}}), Tuple{V70,V70} <: (Tuple{S,S} where {N,S<:NTuple{N,Int}}), Tuple{Type{V70}} <: (Tuple{Type{S}} where {N,S<:NTuple{N,Int}}), Tuple{Type{V70}} <: (Tuple{Type{NTuple{N,Int}}} where N)
t071() = Tuple{Type{V70}} <: (Tuple{Type{<:NTuple{N,Int}}} where N), Tuple{V70,V70} <: (Tuple{NTuple{N,Int},NTuple{M,Int}} where {N,M}), Tuple{V70} <: (Tuple{Union{NTuple{N,Int},Char}} where N), Tuple{Tuple{V70}} <: (Tuple{Tuple{NTuple{N,Int}}} where N), Tuple{Vector{V70}} <: (Tuple{Vector{<:NTuple{N,Int}}} where N), Tuple{Vector{V70}} <: (Tuple{Vector{S}} where {S<:NTuple{N,Int} where N}), Tuple{V70,Val{3}} <: (Tuple{NTuple{N,Int},Val{N}} where N)
t072() = Tuple{Val{3},V70} <: (Tuple{Val{N},NTuple{N,Int}} where N), Tuple{V70,V70} <: (Tuple{NTuple{N,Int},Vararg{Any}} where N), Tuple{Vararg{Int}} <: (Tuple{Int,Vararg{Int,N}} where N), Tuple{Int,Vararg{Int}} <: (Tuple{Int,Vararg{Int,N}} where N), Tuple{Tuple{Int,Vararg{Int}}} <: (Tuple{Tuple{Int,Vararg{Int,N}}} where N), Tuple{Tuple{Int,Vararg{Int}}} <: (Tuple{Tuple{Vararg{Int,N}}} where N), Tuple{Union{Int,Char},Type{T} where T<:Tuple} <: (Tuple{Union{Int,Char},Type{<:NTuple{N,Any}}} where N)

# the words of some exceptions: which function, and which module a name comes from
D73(e::TypeError) = (e.func, e.context, e.got isa Union{Number,Symbol,Module} ? e.got : typeof(e.got))
D73(e) = Symbol(e.msg)
W73(f, xs...) = try; Base.invokelatest(f, xs...); catch e; D73(e); end
module A73; x73 = 1; export x73; const k73 = 4; export k73; z73 = 3; end
module B73; using ..A73; end
import .A73: z73
t073() = W73(isdefinedglobal, 1, :x), W73(Core._typevar, 1, Union{}, Any), W73(Core.memoryrefoffset, 1), W73(Core.memoryrefoffset), W73(Core._typevar, :T), W73(Core._expr, 1), W73(isdefinedglobal, Main)
t074() = W73(setglobal!, B73, :x73, 1), W73(setglobal!, B73, :k73, 1), W73(setglobal!, Main, :z73, 1), W73(swapglobal!, B73, :x73, 1), W73(setglobal!, Main, :sin, 1)
t075() = W73(() -> ccall(:jl_get_excstack, Any, (Any, Cint, Cint), Task(() -> 1), 0, 1)), W73(invoke, identity, 1, 1), W73(invoke, identity, "a", 1)

# tables of Base that were filled when it was built, by the identity of their keys: the second line of some errors comes from one
const I77 = IdDict{Any,Int}(Int => 1, sin => 2, :a => 3, nothing => 4)
t076() = (I77[Int], I77[sin], I77[:a], I77[nothing], haskey(I77, Float64), get(I77, cos, 0), length(I77))
t077() = (d = copy(I77); d[Float64] = 5; delete!(d, sin); (d[Float64], haskey(d, sin), d[Int], length(d), length(I77)))

# ---- a C call whose type names a static parameter
c78(x::T) where T = ccall(:jl_value_ptr, Ptr{T}, (Any,), x)
t078() = (r = Ref(1); GC.@preserve r (p = c78(r); (typeof(p), p == Ptr{Base.RefValue{Int}}(pointer_from_objref(r)))))
c79(::Type{T}, s) where T = ccall(:strlen, Ptr{T}, (Cstring,), s)
t079() = c79(Union{}, "a") === Ptr{Union{}}(1), c79(Int, "ab") === Ptr{Int}(2), typeof(c79(Vector{Any}, "abc"))

# ---- a module that the program begins to use, and another task's exceptions
module Inner81; const k = 2; export k, k2; const k2 = 3; const hidden = 4; end
module Inner82; export z82; z82::Int = 5; end
now(f, xs...) = Base.invokelatest(f, xs...)
t081() = (Core._using(Main, Inner81); (now(isdefinedglobal, Main, :k), now(getglobal, Main, :k2), now(isdefinedglobal, Main, :hidden)))
t082() = (Core._using(Main, Inner82); now(getglobal, Main, :z82))
t083() = try; ccall(:jl_get_excstack, Any, (Any, Cint, Cint), Task(() -> 1), 0, 1); catch e; Symbol(e.msg); end

# ---- which static parameters a call finds
p91(x::Union{Vector{T},T}, y::T) where T = T
t091() = (p91(1, "a") === Union{Int,String}, p91([1], 2), p91(:, Main) === Union{Colon,Module})
p92(x::Union{T,S}, y::T) where {T,S} = (@isdefined(T), @isdefined(S))
t092() = p92(0x1, missing), p92(1, 1)
p93(x::S) where {T,S<:T} = (T, S)
t093() = (a = p93(Integer); (a[1] === Core.TypeEgal{Integer}, a[2], p93(1)))
p94(x::T) where T>:Int64 = @isdefined(T)
t094() = p94(1), p94("a"), p94(Int)
p95(x::T, y::T) where T>:Int64 = 1
p95(x, y) = 2
t095() = p95(1, 2), p95(1, "a"), p95("a", "b")
p96(x::T, y::T) where T>:Integer = 1
t096() = p96(1, "a"), p96(1, 2)
p97(x::Union{Int,T}) where T = @isdefined(T)
t097() = p97(Main), p97(1)
t098() = Tuple{T, Union{Task, S}} where {T, S<:T} <: Tuple{T, Union{Task, T}} where T, Tuple{T, T, Vector{T}} where T <: Tuple{S, S, Any} where S
p99(x::Union{T,S}, y::Type{T}) where {T,S} = (@isdefined(S), T)
t099() = p99(0x1, Int), p99(1, Int), hasmethod(p99, Tuple{Int,DataType})
t100() = (nothing, 1) isa (Tuple{T, S} where {T<:Union{Nothing, Int}, S<:T}), (nothing, 1) isa (Tuple{Union{Int, T}, Union{Nothing, T}} where T)
# ---- a type inside another type, where nothing from inside may decide a variable from outside
p101(::Type{<:Vector{S}}) where S = @isdefined(S)
t101() = Type{Vector} <: (Type{<:Vector{S}} where S), Vector{Vector} <: (Vector{<:Vector{S}} where S), Type{Array{Int}} <: (Type{<:AbstractArray{T,n}} where {T,n}), (Type{Array{T,1}} where T) <: (Type{<:AbstractArray{T,n}} where {T,n}), Union{Type{Array}, Type{Vector{Int}}} <: (Type{<:AbstractArray{T,n}} where {T,n}), Tuple{Type{Tuple{S} where S}} <: (Tuple{Type{Tuple{T}}} where T)
t102() = hasmethod(p101, Tuple{Type{Vector}}), hasmethod(p101, Tuple{Type{Vector{Int}}}), p101(Vector{Int})
# ---- a union with variables in it, where only an equal type will do
t103() = Vector{Any} <: (Vector{Union{Missing, T}} where T), Vector{Missing} <: (Vector{Union{Missing, T}} where T), Vector{Int} <: (Vector{Union{Missing, T}} where T), Vector{Any} <: (Vector{Union{Int, T}} where T<:Integer), Vector{Integer} <: (Vector{Union{Int, T}} where T), Vector{Real} <: (Vector{Union{Int, T, S}} where {T, S}), Vector{Nothing} <: (Vector{Union{Int, T, S}} where {T, S}), Vector{Union{Int,Float64}} <: (Vector{Union{T,S}} where {T<:Integer,S<:Integer})
t104() = Vector{Union{Nothing,Vector{Int}}} <: (Vector{Union{Nothing, Vector{T}}} where T), Vector{Union{Nothing,Vector{Int},Vector{Any}}} <: (Vector{Union{Nothing, Vector{T}}} where T), Vector{Union{Vector{Int},Vector{Any}}} <: (Vector{Union{Vector{T}, Vector{S}}} where {T,S}), Vector{Union{Missing, Array}} <: (Vector{Union{Missing, Array{T}}} where T), (Vector{Union{P,Int}} where P) <: (Vector{Union{Int,Nothing,T}} where T), (Vector{P} where P>:Int) <: (Vector{Union{Int,T}} where T)
p105(::Type{Union{Int, T}}, ::T) where T = T
t105() = p105(Any, :a), p105(Union{Int,Nothing}, nothing), p105(Union{Int,Nothing}, 1), p105(Union{Int,Symbol,Nothing}, :a)
p106(::AbstractArray{Union{Missing, T}}) where T = @isdefined(T) ? T : :none
t106() = p106(Any[1]), p106(Union{Missing,Int}[1]), p106(Union{Missing,Int,Symbol}[1]), p106(Missing[missing]), p106(Union{Missing, Array{Int}}[]), hasmethod(p106, Tuple{Vector{Int}})
p107(::Vector{Union{T, S}}, ::S) where {T,S} = @isdefined(T) ? T : :none, @isdefined(S) ? S : :none
t107() = p107(Any[], 1), p107(Int[], 1), p107(Union{Int,Symbol}[], 1), p107(Union{Int,Symbol,Nothing}[], 1), hasmethod(p107, Tuple{Vector{Int},Symbol})
p108(::Type{Union{T, Missing}}, ::Type{Union{T, Nothing}}) where T = T
t108() = p108(Union{Int,Missing}, Union{Int,Nothing}), p108(Missing, Nothing), p108(Any, Any), hasmethod(p108, Tuple{Type{Union{Int,Missing}},Type{Union{Symbol,Nothing}}})
p109(x::S, y::S) where {T, S<:Union{Task,T}} = @isdefined(T) ? T : :none, S
t109() = p109(Tuple, Tuple{Int64}), p109(Tuple, Tuple), p109(1, 2)
# ---- a lower bound, also one that isn't below the upper one or is a variable itself
t110() = Tuple{Int64} <: (Tuple{T} where Integer<:T<:Vector), Tuple{Int64} <: (Tuple{T} where Integer<:T<:Int64), Tuple{Integer} <: (Tuple{T} where Integer<:T<:Union{Nothing,Int64}), Tuple{UInt8} <: (Tuple{T} where Integer<:T<:Union{Nothing,Int64}), Tuple{Vector} <: (Tuple{T} where Integer<:T<:Vector), Vector{Int64} <: (Vector{T} where Integer<:T<:Union{Nothing,Int64}), Vector{Integer} <: (Vector{T} where Integer<:T<:Union{Nothing,Int64}), Vector{Vector} <: (Vector{T} where Integer<:T<:Vector)
t111() = Tuple{Int64} <: (Tuple{T} where {S, T>:S}), Vector{Int64} <: (Vector{T} where {S, T>:S}), Tuple{Vector{Int64},Vector{Integer}} <: (Tuple{Vector{T},Vector{S}} where {S, T>:S}), Tuple{Vector{Integer},Vector{Int64}} <: (Tuple{Vector{T},Vector{S}} where {S, T>:S})
# ---- a counted tail against an open one: which signature is the more specific
p112(x::Int64, y::T, z::Vararg{T,2}) where T = 1
p112(x::T, y::T...) where T = 2
t112() = p112(1, 2, 3, 4), p112(1, 2, 3), p112(1, :a, :b, :c), p112(:a, :b, :c, :d)
p113(x::Tuple{T, Vararg{T,N}}, y::Vector{T}, z::Vararg{T,N}) where {T,N} = 1
p113(x::Tuple{T,T}, y::Vararg{T,2}) where T = 2
t113() = p113((Any[], Any[]), Any[], Any[]), p113((1, 2), [3], 4), p113((1, 2), 3, 4)
t114() = (Val(0), 1) isa (Tuple{Val{N}, Int, Vararg{Int, N}} where N), (Val(0), 1) isa (Tuple{Val{N}, Vararg{Int, N}} where N), (Val(1), 1) isa (Tuple{Val{N}, Vararg{Int, N}} where N)
# ---- static parameters that a union or an inner `where` decides, and some that nothing does
p115(::Type{Vector{P} where P<:T}) where T = @isdefined(T) ? T : :none
t115() = p115(Vector{<:Integer}), p115(Vector)
p116(::Type{Vector{P} where P>:T}) where T = @isdefined(T) ? T : :none
t116() = p116(Vector{P} where P>:Int)
p117(::Vector{Vector{P} where P<:T}, ::T) where T = T
t117() = p117((Vector{P} where P<:Integer)[], 1), p117((Vector{P} where P<:Any)[], 1)
p118(::Type{Tuple{P,P} where P<:T}) where T = @isdefined(T) ? T : :none
t118() = hasmethod(p118, Tuple{Type{Tuple{Int,Int}}}), Vector{Tuple{Int,Int}} <: (Vector{Tuple{P,P} where P<:T} where T), Vector{Tuple{Integer,Integer}} <: (Vector{Tuple{P,P} where P<:T} where T), Vector{Vector{Int}} <: (Vector{Vector{P} where P<:T} where T)
p119(::Pair{Int, Union{Array{Int64}, S}}) where {T, S<:Type{T}} = S, @isdefined(T) ? T : :none
t119() = p119(Pair{Int, Union{Type{Tuple{Int64}}, Array{Int64}}}(1, Tuple{Int64}))
p120(::Vector{Union{Int, T}}) where T = T
t120() = p120(Union{Int, Type{Int}}[]), p120(Union{Int, Type{Int}, Type{Bool}}[])
p121(x::T, y::Union{Nothing,Vector{T}}) where T = T
t121() = p121(Int, nothing), p121(Int, DataType[]), hasmethod(p121, Tuple{Type{Int},Vector{Int}})
p122(::S) where {T, S<:AbstractVector{T}} = T
t122() = p122([1]), p122(1:2), p122(Any[1])
p123(::Type{Vector{P} where P<:T}, ::Vector{T}) where T = T
t123() = p123(Vector{<:Integer}, Integer[])
p124(::Union{AbstractVector{T}, AbstractVector{Bool}}) where T = @isdefined(T) ? T : :none
t124() = p124([1]), p124([true]), p124(Any[])
p125(::Union{Vector{T}, AbstractVector{Bool}}) where T = @isdefined(T) ? T : :none
t125() = p125([1]), p125([true])
p126(::Union{Int, Vector{Int}, Vector{T}}) where T = @isdefined(T) ? T : :none
t126() = p126([1]), p126([true]), p126(1)
p127(::Vector{S}, ::T) where {T, S<:T} = S, T
t127() = p127([1], 2), p127(Any[1], 2), p127(Integer[1], 2), p127(Integer[1], "a"), p127([1], "a")
p128(::Vector{S}, ::T, ::T) where {T, S<:T} = S, T
t128() = p128([1], 2, 3), hasmethod(p128, Tuple{Vector{Int},Int,String}), hasmethod(p128, Tuple{Vector{Any},Int,String}), hasmethod(p128, Tuple{Vector{Integer},Int,Int})
p129(::Vector{T}, ::Type{Vector{P} where P>:T}) where T = T
t129() = p129([1], Vector{P} where P>:Int)
p130(::Matrix{Type{P} where P>:S}) where S = @isdefined(S) ? S : :none
t130() = p130(Matrix{Type{P} where P>:Int}(undef, 0, 0))
p131(::Union{Tuple{T}, Tuple{Int}, T}) where T = @isdefined(T) ? T : :none
t131() = p131((1,)), p131(("a",)), p131(1)
p132(::Vector{Type{P} where P>:S}, ::Vararg{Vector{S}}) where S = @isdefined(S) ? S : :none
t132() = p132(Vector{Type{P} where P>:Int}(undef, 0), Int[]), p132(Vector{Type{P} where P>:Int}(undef, 0))
p133(::Vector{Type{P} where P>:S}, ::Vector{S}) where S = @isdefined(S) ? S : :none
t133() = p133(Vector{Type{P} where P>:Int}(undef, 0), Int[])
p134(::S) where {T, S<:(Ref{P} where P<:T)} = @isdefined(T) ? T : :none
t134() = p134(Ref(1))
p135(::S) where {T, S<:AbstractVector{<:T}} = @isdefined(T) ? T : :none
t135() = p135([1]), p135(Integer[1])
p136(::Union{Vector{T}, Vector{Any}}) where T = @isdefined(T) ? T : :none
t136() = p136(Any[]), p136([1]), p136(Vector{Int}[])
p137(::Union{Int, Vector{T}, Vector{Any}}) where T = @isdefined(T) ? T : :none
t137() = p137(Any[]), p137([1]), p137(1)
p138(::Union{Vector{T}, Vector{Any}, Matrix{Any}}) where T = @isdefined(T) ? T : :none
t138() = p138(Any[]), p138([1]), p138(Any[1 2])
p139(::Union{Vector{T}, Vector{Any}}, ::T) where T = @isdefined(T) ? T : :none
t139() = p139(Any[], 1), p139([1], 1), hasmethod(p139, Tuple{Vector{Int},Symbol}), p139(Any[], "a")
p140(::Union{Tuple{T}, Tuple{Any}, T}) where T = @isdefined(T) ? T : :none
t140() = p140((1,)), p140(1)
