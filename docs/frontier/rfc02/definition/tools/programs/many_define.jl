# Programs that define things while they run: methods, types, constants and globals. Each uses names of its own, that end in its number.
#
# `@top begin ... end` stands for what `eval` does with each statement in turn, and gives the value of the last. rc1's lowerer runs beforehand, so the
# program's code holds a `CodeInfo` for each statement, and hands it to `jl_eval_thunk`.
#
# Not here: `module ... end`, which is no thunk, and `@enum` and what else asks for the lowerer again while it runs.
macro top(block)
    steps = Any[]
    function step(x)
        x isa LineNumberNode && return
        x isa Expr && x.head in (:toplevel, :block) && return foreach(step, x.args)
        x isa Expr && x.head === :$ && (x = Core.eval(__module__, x.args[1]))       # a statement that's computed
        y = Meta.lower(__module__, x)
        y isa Expr && y.head === :toplevel && return foreach(step, y.args)
        y isa Symbol && (y = Meta.lower(__module__, :(Core.getglobal($__module__, $(QuoteNode(y))))))      # a statement that's only a name
        push!(steps, :(ccall(:jl_eval_thunk, Any, (Any, Any, Cint), $__module__, $(QuoteNode(y.args[1])), 1)))
    end
    step(block)
    esc(Expr(:block, steps...))
end
says(f, message) = try f(); false catch e; e isa ErrorException && e.msg == message end
fails(f, T) = try f(); false catch e; e isa T end

f21() = 1
f22() = 1
f23(x::Int) = 1
function f24(n)
    n == 0 && return :old
    n == 3 && @top f24(n) = :new
    f24(n - 1)
end
global g31

# ---- methods
function t001()
    @top begin f1(x) = x + 1; f1(2) end
end
function t002()
    @top begin f2(x::Int) = 1; f2(x::String) = 2; f2(x) = 3; (f2(1), f2("a"), f2(:b)) end
end
function t003()
    a = @top begin f3(x) = x; f3(1) end
    b = @top begin f3(x) = 10x; f3(1) end
    (a, b)
end
function t004()
    @top begin f4(x, ys...) = (x, length(ys), ys); (f4(1), f4(1, 2, 3)) end
end
function t005()
    @top begin f5(x; k = 1) = x + k; (f5(1), f5(1; k = 5)) end
end
function t006()
    @top begin f6(x::T, y::T) where T = T; f6(x, y) = nothing; (f6(1, 2), f6(1, "a")) end
end
function t007()
    @top begin f7(x, y = 2x, z = x + y) = (x, y, z); (f7(1), f7(1, 5), f7(1, 5, 0)) end
end
function t008()
    @top begin f8(x::Int, y) = 1; f8(x, y::Int) = 2; (f8(1, :a), f8(:a, 1), fails(() -> f8(1, 1), MethodError)) end
end
function t009()
    @top begin f9(x) = 1; f9(x::Int) = 2; (f9(1), invoke(f9, Tuple{Any}, 1)) end
end
function t010()
    @top begin f10(x::Vector{T}, n::T) where {T<:Integer} = (T, x[1] + n); f10([3], 4) end
end
function t011()
    @top begin f11 = 3; says(() -> Core.define_method(Main, :f11), "cannot define function f11; it already has a value") end
end
function t012()
    @top begin function f12 end; a12 = applicable(f12, 1); f12(x) = x; (a12, applicable(f12, 1), f12(5)) end
end
function t013()
    @top begin f13(n) = x -> x + n; f13(3)(4) end
end
function t014()
    @top begin
        function f14()
            n = 0
            up() = (n += 1)
            up(); up()
            n
        end
        f14()
    end
end
function t015()
    @top begin s15 = 0; for i in 1:4; global s15 += i; end; s15 end
end
function t016()
    @top begin f16(x, y = 1; z = 2) = (x, y, z); (f16(0), f16(0, 5), f16(0; z = 7), f16(0, 5; z = 7)) end
end

# ---- worlds
function t021()
    @top f21() = 2
    (f21(), Base.@invokelatest(f21()), Base.invokelatest(f21))
end
function t022()
    w = Base.get_world_counter()
    @top f22() = 2
    (Base.invoke_in_world(w, f22), Base.invokelatest(f22), Base.invoke_in_world(Base.get_world_counter(), f22))
end
function t023()
    @top f23(x::String) = 2
    e = try f23("a") catch e; e end
    (e isa MethodError, e.f === f23, e.args == ("a",), Base.invokelatest(f23, "a"))
end
function t024()
    a = f24(5)
    (a, f24(1), Base.invokelatest(f24, 1))
end
function t025()
    a = isdefined(Main, :x25)
    @top x25 = 1
    (a, isdefined(Main, :x25), Base.invokelatest(isdefined, Main, :x25), Base.invokelatest(getglobal, Main, :x25))
end
function t026()
    @top const c26 = 1
    (Base.invokelatest(getglobal, Main, :c26), Base.invokelatest(isconst, Main, :c26))
end

# ---- constants and globals
function t031()
    a = isdefined(Main, :g31)
    @top g31 = 5
    (a, isdefined(Main, :g31), Base.invokelatest(getglobal, Main, :g31))
end
function t032()
    @top begin const c32 = 7; c32 + 1 end
end
function t033()
    @top begin const c33 = 1; f33() = c33; a33 = f33(); const c33 = 2; (a33, f33(), c33) end
end
function t034()
    @top begin const c34 = 1; says(() -> Core.setglobal!(Main, :c34, 2), "invalid assignment to constant Main.c34. This redefinition may be permitted using the `const` keyword.") end
end
function t035()
    @top begin g35::Int = 3; g35 = 4.0; (g35, Core.get_binding_type(Main, :g35), fails(() -> Core.setglobal!(Main, :g35, "a"), TypeError)) end
end
function t036()
    fails(() -> Core.setglobal!(Base, :nothing_like_it_36, 1), ErrorException)
end
function t037()
    @top begin global g37; a37 = isdefined(Main, :g37); g37 = 5; (a37, isdefined(Main, :g37), g37) end
end
function t038()
    @top begin g38 = 1; says(() -> Core.declare_const(Main, :g38, 2), "cannot declare Main.g38 constant; it was already declared global") end
end
function t039()
    @top begin const A39{T} = Array{T,2}; A39{Int} === Matrix{Int} end
end
function t040()
    @top begin g40 = 1; const c40 = 1; (isconst(Main, :g40), isconst(Main, :c40), isconst(Main, :nothing_40)) end
end

# ---- types with constructors of their own
function t041()
    @top begin struct P41; x::Int; y; P41(x) = new(x, 2x); end; p41 = P41(3); (p41.x, p41.y) end
end
function t042()
    @top begin struct P42; x::Int; P42(x) = x < 0 ? error("no") : new(x); end; (P42(3).x, says(() -> P42(-1), "no")) end
end
function t043()
    @top begin mutable struct M43; n::Int; M43() = new(1); end; m43 = M43(); m43.n += 2; m43.n end
end
function t044()
    @top begin mutable struct M44; const a::Int; @atomic b::Int; M44(a, b) = new(a, b); end; m44 = M44(1, 2) end
    @top begin
        @atomic m44.b += 5
        (m44.a, @atomic(m44.b), fails(() -> m44.a = 3, ErrorException))
    end
end
function t045()
    @top begin mutable struct L45; v::Int; next::Union{L45,Nothing}; L45(v, n) = new(v, n); end; L45(1, L45(2, nothing)).next.v end
end
function t046()
    @top begin mutable struct S46; self::S46; S46() = new(); end; s46 = S46(); a46 = isdefined(s46, :self); s46.self = s46; (a46, isdefined(s46, :self), s46.self.self === s46) end
end
function t047()
    @top begin struct B47{T}; x::T; B47{T}(x) where T = new{T}(x); end; B47(x::T) where T = B47{T}(x); (B47(1) isa B47{Int}, typeof(B47("a")) === B47{String}, B47{Any}(1).x) end
end
function t048()
    @top begin struct R48{T<:Real}; x::T; R48{T}(x) where T = new{T}(x); end; (R48{Int}(1).x, fails(() -> R48{String}, TypeError)) end
end
function t049()
    @top begin struct C49; n::Int; C49(n) = new(n); end; (c::C49)(x) = c.n + x; C49(3)(4) end
end
function t050()
    a = @top begin struct P50; x::Int; P50(x) = new(x); end; P50 end
    b = @top begin struct P50; x::Int; P50(x) = new(x); end; P50 end
    c = @top begin struct P50; x::Int; y::Int; P50(x) = new(x, x); end; P50 end
    (a === b, a === c, fieldcount(a), fieldcount(c))
end
function t051()
    @top begin abstract type A51 end; struct C51 <: A51; C51() = new(); end; f51(::A51) = :a; f51(x) = :b; (f51(C51()), f51(1), C51 <: A51, supertype(C51) === A51, isabstracttype(A51)) end
end
function t052()
    @top begin primitive type Q52 16 end; q52 = reinterpret(Q52, 0x0102); (sizeof(Q52), isbitstype(Q52), reinterpret(UInt16, q52)) end
end
function t053()
    @top begin struct P53; a::Int; b::String; P53(a) = new(a); end; (fieldnames(P53) == (:a, :b), fieldtype(P53, :b), fieldtypes(P53) == (Int, String), isdefined(P53(1), :b)) end
end
function t054()
    @top begin struct E54; E54() = new(); end; Base.length(::E54) = 42; Base.isempty(::E54) = false; (length(E54()), isempty(E54())) end
end
function t055()
    @top begin struct V55 <: AbstractVector{Int}; n::Int; V55(n) = new(n); end; Base.size(v::V55) = (v.n,); Base.getindex(v::V55, i::Int) = 10i; sum(V55(3)) end
end
function t056()
    @top begin struct T56{A,B}; a::A; b::B; T56(a::A, b::B) where {A,B} = new{A,B}(a, b); end; const H56{B} = T56{Int,B}; (T56(1, 2) isa H56, T56(:a, 2) isa H56, H56{Int} === T56{Int,Int}) end
end

function t057()
    @top begin mutable struct M57; const a::Int; @atomic b::Int; M57(a, b) = new(a, b); end; (isconst(M57, :a), isconst(M57, :b), Base.isfieldatomic(M57, :b)) end
end
function t058()
    @top begin struct N58; v::Int; next::Union{N58,Nothing}; N58(v, n) = new(v, n); end; n58 = N58(1, N58(2, nothing)); (n58.next.v, n58.next.next === nothing, isbitstype(N58)) end
end
function t059()
    @top begin struct T59; xs::Vector{T59}; T59(xs) = new(xs); end; length(T59([T59(T59[])]).xs[1].xs) end
end

# ---- types with the constructors that rc1 gives them
function t061()
    @top begin struct P61; x::Int; y; end; (P61(1, 2).x, P61(3, :a).y) end
end
function t062()
    @top begin struct P62; x::Int; end; (P62(1).x, P62(2.0).x, fails(() -> P62("a"), MethodError)) end
end
function t063()
    @top begin struct B63{T}; x::T; end; (B63(1) isa B63{Int}, B63{Any}(1).x, B63{Float64}(1).x) end
end
function t064()
    @top begin struct E64 end; (E64() === E64(), sizeof(E64)) end
end
function t065()
    @top begin mutable struct M65; a; b::Int; end; m65 = M65(1, 2); m65.a = :x; (m65.a, m65.b) end
end
function t066()
    @top begin struct B66{T,N}; x::NTuple{N,T}; end; (B66((1, 2)).x, B66((1, 2)) isa B66{Int,2}) end
end
function t067()
    @top begin struct P67; x::Int; y; end; P67(x) = P67(x, :new); (P67(1).y, fails(() -> P67(1, 2, 3), MethodError)) end
end
function t068()
    @top begin struct R68{T<:Real}; x::T; end; (R68(1).x, fails(() -> R68("a"), MethodError)) end
end
function t069()
    @top begin Base.@kwdef struct K69; x::Int = 1; y::Int = 2x; end; (K69().y, K69(x = 5).y) end
end
function t070()
    @top begin primitive type E70 <: Enum{Int32} 32 end; E70(x::Integer) = reinterpret(E70, Int32(x)); (Int(E70(5)), E70(0) < E70(1), E70(2) === E70(2)) end
end

# ---- methods for what `Base` calls
function t071()
    @top begin struct I71; n::Int; I71(n) = new(n); end; Base.iterate(i::I71, k = 1) = k > i.n ? nothing : (k, k + 1); s71 = 0; for x in I71(4); global s71 += x; end; s71 end
end
function t072()
    @top begin struct W72; n::Int; W72(n) = new(n); end; Base.convert(::Type{W72}, n::Int) = W72(n); v72 = W72[]; push!(v72, 3); v72[1].n end
end
function t073()
    @top begin mutable struct Q73; n::Int; Q73(n) = new(n); end; a73 = Q73(1) == Q73(1); Base.:(==)(a::Q73, b::Q73) = a.n == b.n; (a73, Q73(1) == Q73(1), Q73(1) != Q73(2)) end
end
function t074()
    @top begin struct S74; S74() = new(); end; Base.show(io::IO, ::S74) = print(io, "s74"); repr(S74()) == "s74" end
end
function t075()
    @top begin abstract type A75 end; A75(x::Int) = 10x; A75(2) end
end

# ---- generated functions: the generator hands over a `CodeInfo` that was made beforehand. It runs once, since inference writes into what it gave
code76() = only(a for s in Meta.lower(Main, :(f76(x) = (x, 76))).args[1].code if s isa Expr for a in s.args if a isa Core.CodeInfo)
const CODE76 = code76()
function t076()
    @top begin
        gen76(world::UInt, source, self, x) = CODE76
        $(Expr(:function, :(f76(x)), Expr(:block, Expr(:meta, :generated, :gen76), Expr(:meta, :generated_only), nothing)))
        (f76(5), f76(6))
    end
end

# ---- definitions that fail
function reason(f)
    try f(); "none" catch e; e isa Union{ErrorException,ArgumentError} ? e.msg : "another" end
end
function t081()
    reason(() -> @top struct X81 <: Int end) == "invalid subtyping in definition of X81: can only subtype abstract types."
end
function t082()
    reason(() -> @top Core.typeof(x::Int) = 1) == "cannot add methods to builtin function `typeof`"
end
function t083()
    @top g83 = 1
    reason(() -> @top struct g83 end) == "cannot declare Main.g83 constant; it was already declared global"
end
function t084()
    fails(() -> @top(struct X84; x::3; end), TypeError)
end
function t085()
    reason(() -> @top f85(x::T, y) where {T<:Int,U} = 1) == "none"
end

# ---- more of the top level
function t091()
    @top begin f91(x) = g91(x); g91(x) = x + 1; f91(1) end
end
function t092()
    @top g92() = 1
    e = try g92() catch e; e end
    (e isa MethodError, Base.invokelatest(g92))
end
function t093()
    @top begin const add93 = let k = 5; x -> x + k; end; add93(1) end
end
function t094()
    @top begin v94 = [2x for x in 1:3]; (v94[1], v94[3], length(v94)) end
end
function t095()
    @top begin r95 = 0; try; error("a"); catch e; global r95 = e.msg == "a" ? 1 : 2; finally; global r95 += 10; end; r95 end
end
function t096()
    @top begin for T in (Int8, Int16); global f96(x::T) = 8sizeof(x); end; (f96(Int8(1)), f96(Int16(1))) end
end
function t097()
    @top f97(x; k = 1) = x + k
    Base.invokelatest(f97, 1; k = 2)
end
function t098()
    @top begin import Base: length as len98; len98((1, 2)) end
end
function t099()
    @top begin using Base: Fix2; Fix2(-, 1)(5) end
end

# ---- definitions of all kinds
function t101()
    a = @top begin abstract type A101 end; A101 end
    b = @top begin abstract type A101 end; A101 end
    c = @top begin abstract type A101 <: Integer end; A101 end
    (a === b, a === c, supertype(a), supertype(c))
end
function t102()
    a = @top begin primitive type Q102 8 end; Q102 end
    b = @top begin primitive type Q102 8 end; Q102 end
    c = @top begin primitive type Q102 16 end; Q102 end
    (a === b, a === c, sizeof(a), sizeof(c))
end
function t103()
    @top begin global g103::Int = 1 end
    (reason(() -> @top global g103::Float64), Base.invokelatest(getglobal, Main, :g103)) ==
        ("cannot set type for global Main.g103. It already has a value or is already set to a different type.", 1)
end
function t104()
    @top begin bitrotate(x) = :mine; (bitrotate(1), Base.bitrotate(1, 1), bitrotate === Base.bitrotate) end
end
function t105()
    @top begin import Base: bitreverse; struct X105; X105() = new(); end; bitreverse(::X105) = 1; (Base.bitreverse(X105()), bitreverse === Base.bitreverse) end
end
function t106()
    @top begin const a106 = 1; const b106 = a106 + 1; (a106, b106) end
end
function t107()
    @top begin f107(x::Vararg{Int,2}) = x; (f107(1, 2), fails(() -> f107(1), MethodError)) end
end
function t108()
    @top begin f108(x::Int...; k...) = (x, length(k)); (f108(), f108(1, 2; a = 1, b = 2)) end
end
function t109()
    @top begin f109(x)::Float64 = x; (f109(1), f109(2.5)) end
end
function t110()
    @top begin function f110(n); g(k) = k == 0 ? 0 : k + g(k - 1); g(n); end; f110(4) end
end
function t111()
    @top begin f111() = (n = 0; (() -> (n += 1), () -> n)); (up111, now111) = f111(); up111(); up111(); now111() end
end
function t112()
    @top begin f112(g, x) = g(x); f112(4) do x; x + 1; end end
end
function t113()
    @top begin a113, b113 = 1, 2; a113, b113 = b113, a113; (a113, b113) end
end
function t114()
    @top begin
        abstract type A114{T} end
        struct C114{T} <: A114{T}; x::T; C114(x::T) where T = new{T}(x); end
        f114(::A114{T}) where T = T
        (f114(C114(1)), C114{Int} <: A114{Int}, C114{Int} <: A114{Any}, C114 <: A114, supertype(C114{Int}) === A114{Int})
    end
end
function t115()
    @top begin struct X115; n::Int; X115(n) = new(n); end; Base.promote_rule(::Type{X115}, ::Type{Int}) = X115; Base.convert(::Type{X115}, n::Int) = X115(n) end
    @top begin f115(a::X115, b::X115) = a.n + b.n; f115(a, b) = f115(promote(a, b)...); f115(X115(1), 2) end
end
function t116()
    @top begin struct G116; n::Int; G116(n) = new(n); end; Base.getproperty(x::G116, s::Symbol) = s === :twice ? 2getfield(x, :n) : getfield(x, s); (G116(3).twice, G116(3).n) end
end
function t117()
    @top begin struct Err117 <: Exception; code::Int; Err117(c) = new(c); end; try; throw(Err117(3)); catch e; e.code; end end
end
function t118()
    @top begin ⊕(a, b) = 10a + b; struct Δ118; α::Int; Δ118(α) = new(α); end; (1 ⊕ 2, Δ118(5).α) end
end
function t119()
    @top begin @inline f119(@nospecialize(x)) = x; @noinline g119(x) = f119(x); g119(3) end
end
function t120()
    @top begin f120(x::Union{Int,Nothing} = nothing) = x === nothing; (f120(), f120(1)) end
end
function t121()
    @top begin f121(::Type{Int}) = 1; f121(::Type{<:Integer}) = 2; f121(::Type) = 3; (f121(Int), f121(Int8), f121(String), f121(Vector)) end
end
function t122()
    @top begin struct A122{N}; A122{N}() where N = new{N}(); end; f122(::A122{N}) where N = N; (f122(A122{4}()), f122(A122{:x}()), f122(A122{(1, 2)}())) end
end
function t123()
    @top begin f123((a, b)::Tuple{Int,Int}, (; c)) = a + b + c; f123((1, 2), (; c = 3)) end
end
function t124()
    @top begin i124 = 0; while true; global i124 += 1; i124 == 2 && continue; i124 > 3 && break; end; i124 end
end
function t125()
    e = try @top nothing_125 catch e; e end
    (e isa UndefVarError, e.var, e.scope === Main)
end
function t126()
    @top begin function f126 end; fails(() -> f126(1), MethodError) end
end
function t127()
    @top begin struct X127; x::Int; X127(x) = new(x); end; (X127(2.0).x, fails(() -> X127(2.5), InexactError)) end
end
function t128()
    @top begin f128(x) = 1; f128(x::Int) = invoke(f128, Tuple{Any}, x) + 1; f128(5) end
end
function t129()
    @top begin struct D129; a::Int; b::Int; D129(a, b) = new(a, b); end; D129(1, 2) === D129(1, 2) && D129(1, 2) == D129(1, 2) && D129(1, 2) !== D129(1, 3) end
end
function t130()
    @top begin struct N130{T}; x::T; n::Union{N130{T},Nothing}; N130(x::T, n) where T = new{T}(x, n); end; N130(1, N130(2, nothing)).n.x end
end
function t131()
    f = @top begin h131(x) = x + 1; h131 end
    g = @top x -> x + 2
    (Base.invokelatest(f, 1), Base.invokelatest(g, 1), f isa Function, fails(() -> f(1), MethodError))
end
function t132()
    @top begin struct K132; x::Int; K132(; x = 5) = new(x); end; (K132().x, K132(x = 6).x) end
end
function t133()
    @top begin f133(x) = @isdefined(y133) ? y133 : x; a133 = f133(1); y133 = 2; (a133, f133(1)) end
end
function t134()
    @top begin let a = 1; global f134() = (a += 1); end; f134(); f134() end
end

# ---- what a generator sees, and what's refused while it runs. It notes that in a list that the program makes
macro generated_by(gen, f)
    esc(Expr(:function, :($f(x)), Expr(:block, Expr(:meta, :generated, gen), Expr(:meta, :generated_only), nothing)))
end
const CODE141, CODE142, CODE144, CODE145 = code76(), code76(), code76(), code76()       # one for each, since inference writes into them
in_pure() = ccall(:jl_is_in_pure_context, Int8, ())
no_newest() = Base.get_world_counter() == typemax(UInt)
function t141()
    @top begin
        seen141 = Any[]
        gen141(world::UInt, source, self, x) = (push!(seen141, (in_pure(), no_newest())); CODE141)
        @generated_by gen141 f141
        (f141(5), seen141[1], in_pure(), no_newest())
    end
end
function t142()
    @top begin
        seen142 = Any[]
        gen142(world::UInt, source, self, x) = (push!(seen142, reason(yield)); CODE142)
        @generated_by gen142 f142
        (f142(5), seen142[1] == "task switch not allowed from inside staged nor pure functions", reason(yield) == "none")
    end
end
function t143()
    @top begin
        gen143(world::UInt, source, self, x) = error("no code")
        @generated_by gen143 f143
        (fails(() -> f143(5), ErrorException), in_pure())
    end
end
function t144()
    @top begin
        seen144 = Any[]
        checked() = ccall(:jl_check_top_level_effect, Cvoid, (Any, Cstring), Main, "eval")
        gen144(world::UInt, source, self, x) = (push!(seen144, reason(checked)); CODE144)
        @generated_by gen144 f144
        (f144(5), seen144[1] == "eval cannot be used in a generated function", reason(checked) == "none")
    end
end
function t145()
    @top begin
        seen145 = Any[]
        age() = ccall(:jl_get_tls_world_age, UInt, ())
        gen145(world::UInt, source, self, x) = (push!(seen145, Base.invokelatest(age) == age()); CODE145)
        @generated_by gen145 f145
        later145() = 1
        (f145(5), seen145[1])
    end
end

# ---- C calls in code that's made while running: their types are worked out when the method is defined
function t151()
    @top begin f151(s) = ccall(:strlen, Csize_t, (Cstring,), s); f151("four") end
end
function t152()
    @top begin f152(s::String) = ccall(:jl_cstr_to_string, Any, (Ptr{UInt8},), s); f152("as it is") end
end
function t153()
    @top begin f153(x::T) where T = ccall(:jl_value_ptr, Ptr{T}, (Any,), x); f153(Ref(1)) isa Ptr{Base.RefValue{Int}} end
end
function t154()
    @top begin f154(s) = ccall(:strlen, Base.Cint, (Cstring,), s); f154("abcd") end
end
function t155()
    @top begin const W155 = UInt16; f155(s) = ccall(:strlen, W155, (Cstring,), s); f155("abc") end
end
wrong(f) = try f(); "none" catch e; e isa ErrorException ? e.msg : e isa TypeError ? (e.func, e.context, e.expected, e.got) : e isa UndefVarError ? e.var : typeof(e) end
function t156()
    wrong(() -> @top f156() = ccall(:strlen, Union{Int,Nothing}, (Cstring,), "abc")) == "ccall method definition: return type doesn't correspond to a C type"
end
function t157()
    wrong(() -> @top f157() = ccall(:strlen, Int, (Cstring, Integer), "abc", 1)) == "ccall method definition: argument 2 type doesn't correspond to a C type"
end
function t158()
    wrong(() -> @top f158(x::T) where T = ccall(:strlen, T, (Cstring,), "abc"))[1:3]
end
function t159()
    wrong(() -> @top f159() = ccall(:strlen, Ptr{Int,Int}, (Cstring,), "abc")) == "could not evaluate ccall return type (it might depend on a local variable)"
end
function t160()
    wrong(() -> @top f160() = ccall(:strlen, Int, (Nope,), "abc"))
end
function t161()
    [wrong(() -> @top f161a() = ccall(:strlen, Tuple{Int}, (Cstring,), "abc")), wrong(() -> @top f161b() = ccall(:strlen, Vector, (Cstring,), "abc")),
     wrong(() -> @top f161c() = ccall(:strlen, Ref{Int}, (Cstring,), "abc")), wrong(() -> @top f161d() = ccall(:strlen, String, (Vararg{Int},), "abc")),
     wrong(() -> @top f161e() = ccall(:strlen, DataType, (Cstring,), "abc"))] == ["none", "ccall method definition: return type doesn't correspond to a C type",
     "none", "ccall method definition: Vararg not allowed for argument list", "ccall method definition: return type doesn't correspond to a C type"]
end
function t162()
    @top begin f162(::Type{T}, s) where T = ccall(:strlen, Ptr{T}, (Cstring,), s); (typeof(f162(Int, "ab")), typeof(f162(String, "ab"))) end
end
