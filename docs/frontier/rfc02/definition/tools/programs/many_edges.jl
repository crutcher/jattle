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
t003() = isdefinedglobal(Main, :sin, false), isdefinedglobal(Main, :sin), isdefinedglobal(Main, :g71, false)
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
