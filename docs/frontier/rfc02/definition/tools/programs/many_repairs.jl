macro top(block)
    steps = Any[]
    function step(x)
        x isa LineNumberNode && return
        x isa Expr && x.head in (:toplevel, :block) && return foreach(step, x.args)
        y = Meta.lower(__module__, x)
        y isa Expr && y.head === :toplevel && return foreach(step, y.args)
        push!(steps, :(ccall(:jl_eval_thunk, Any, (Any, Any, Cint), $__module__, $(QuoteNode(y.args[1])), 1)))
    end
    step(block)
    esc(Expr(:block, steps...))
end

# F53. A variable in a lower bound can itself range over abstract types.
t001() = ((Tuple{T,T} where {W>:Real,T>:W}) <: (Tuple{U,U} where U), (1, 1.5) isa (Tuple{T,T} where {W>:Real,T>:W}), (1, 1.5) isa (Tuple{U,U} where U))
t002() = (Tuple{T,T} where {W>:Number,S>:W,T>:S}) <: (Tuple{U,U} where U)
t003() = (Tuple{T,T} where {W>:Int,T>:W}) <: (Tuple{U,U} where U)
function pick_pair end
function t004()
    @top begin
        pick_pair(::Tuple{U,U}) where U = :concrete
        pick_pair(::Tuple{T,T}) where {W>:Real,T>:W} = :wide
    end
    (Base.invokelatest(pick_pair, (1, 2)), Base.invokelatest(pick_pair, (1, 1.5)))
end
function t005()
    ((Tuple{T,Tuple{T}} where {W<:Real,T>:W}) <: (Tuple{U,Tuple{U}} where U),
     (Tuple{T,T} where {W<:Int,T>:W}) <: (Tuple{U,U} where U),
     (Tuple{T,T} where {W<:Union{},T>:W}) <: (Tuple{U,U} where U),
     (Tuple{T,T} where T>:Int) <: (Tuple{U,U} where U))
end

# F60. Under -C x86-64 the product rounds to one, even though fma retains the residual.
function t006()
    x, y = 1.0 + 2.0^-27, 1.0 - 2.0^-27
    (reinterpret(UInt64, muladd(x, y, -1.0)), reinterpret(UInt64, fma(x, y, -1.0)),
     Core.Intrinsics.have_fma(Float64), Core.Intrinsics.have_fma(Float32))
end

# F49. The methods are legal and observable on direct calls.
struct Item
    n::Int
end
Base.getindex(::Vector{Item}, ::Int) = Item(99)
Base.getindex(::Memory{Item}, ::Int) = Item(88)
pick(x::Item) = x.n
pick() = 0
t007() = (a = Item[Item(7)]; (a[1].n, pick(a...)))
t008() = (m = Memory{Item}(undef, 1); m[1] = Item(8); (m[1].n, pick(m...)))

struct Token end
Base.length(::Vector{Token}) = 0
Base.length(::Memory{Token}) = 0
t009() = (a = Token[Token()]; (length(a), tuple(a...)))
t010() = (m = Memory{Token}(undef, 2); (length(m), tuple(m...)))

# F46. Type applications can contain parameters that are values.
function t011()
    @top begin
        mutable struct Chain{T,N}
            tail::Chain{T,1}
            next::Chain{T,:link}
        end
        (fieldtype(Chain{Int,2}, 1) === Chain{Int,1}, fieldtype(Chain{Int,1}, 2) === Chain{Int,:link})
    end
end

# F50. The supertype fails first.
bad = 3
t012() = @top struct BadParent <: Int; a::bad; end

# F51. None of the Vararg forms can stand alone as a field type.
t013() = @top struct BadField; a::Vararg; end
t014() = @top struct BadFieldN; a::Vararg{Int,2}; end

# F52. The error must identify the offending value's type.
t015() = @top struct NoParent <: bad; a::Int; end

# F55. Check a count supplied by substitution as well as one written directly.
t016() = NTuple{:x,Int}
t017() = NTuple{UInt8(2),Int}

# F56. A partially applied type has different fields from the original wrapper.
struct Duo{A,B}
    x::A
    y::B
end
t018() = (isdefined((Duo{A,Int} where A).body, :types), isdefined(Duo.body.body, :types), isdefined(Duo{Int,Int}, :types))
t019() = Core.getfield((Duo{Bool,B} where B).body, :types)

# F57. A local constant installed after entry to this function.
late(include_imports) = Core.isdefinedglobal(Main, :LATE_CONSTANT, include_imports)
function t020()
    before = (late(false), late(true))
    @top const LATE_CONSTANT = 777
    (before, late(false), late(true))
end

# F58. Inspect the argument reported by each TypeError.
@noinline check_binding(m, s, b) = Core.isdefinedglobal(m, s, b)
t021() = check_binding(Main, :sin, nothing)
t022() = try Core.Intrinsics.atomic_fence(:sequentially_consistent, 123) catch e; (e isa TypeError, e.got === 123) end

# F59. Raw writes change the payload while the union selector stays put.
function t023()
    a = Union{Int8,Int64}[Int8(5), Int64(1000)]
    GC.@preserve a unsafe_store!(Ptr{UInt8}(pointer(a)), 0x07, 1)
    (a[1], a[2])
end
t024() = (a = [nothing, nothing]; GC.@preserve a (unsafe_load(Ptr{Nothing}(pointer(a)), 1) === nothing))

# F50 also applies across the entire group.
function t025()
    @top typegroup
        struct EarlyField
            a::bad
        end
        struct LateParent <: Int end
    end
end

# F52. Only an omitted supertype (represented by nothing) defaults to Any.
t026() = @top struct DefaultParent <: nothing end
t027() = @top struct LocalValue <: Token() end
t028() = @top struct MarkerParent <: Vararg end

# F55. The count may occur inside a parameter. Ordinary value parameters stay legal.
const Repeated{N} = Vector{NTuple{N,Int}}
t029() = Repeated{:x}
t030() = (Repeated{2} === Vector{Tuple{Int,Int}}, Val{:x}() isa Val{:x})

# F56. Two applications with the very same arguments have independent field caches.
function t031()
    w = TypeVar(:W)
    a, b = Duo{w,Int}, Duo{w,Int}
    before = isdefined(a, :types)
    fieldtype(a, 1)
    (a === b, before, isdefined(a, :types), isdefined(b, :types))
end

# F57. A weak declaration permits backdating.
weak_binding() = (Core.isdefinedglobal(Main, :LATE_WEAK, false), Core.isdefinedglobal(Main, :LATE_WEAK, true))
function install_weak()
    before = weak_binding()
    @top const LATE_WEAK = 33
    (before, weak_binding())
end
function t032()
    Core.declare_global(Main, :LATE_WEAK, false)
    Base.invokelatest(install_weak)
end

# F58. Both arguments must be symbols before the order is interpreted.
t033() = try Core.Intrinsics.atomic_fence(:bad_order, 45) catch e; e isa TypeError && e.got === 45 end
t034() = try Core.Intrinsics.atomic_fence(23, 45) catch e; e isa TypeError && e.got === 23 end

# F59. Offset within the wide member, then a write across two payload slots.
function t035()
    a = Union{Int8,Int64}[Int8(5), Int64(1000)]
    GC.@preserve a unsafe_store!(Ptr{UInt8}(pointer(a)) + 9, 0x01)
    (a[1], a[2])
end
function t036()
    a = Union{Int8,Int64}[Int64(0), Int8(6)]
    GC.@preserve a unsafe_store!(Ptr{UInt16}(pointer(a) + 7), 0x1234)
    (a[1], a[2])
end
function t037()
    a = [nothing, nothing]
    GC.@preserve a unsafe_store!(Ptr{Nothing}(pointer(a)), nothing, 2)
    a[2] === nothing
end

# F51. Core's own names that it doesn't export, and the type of a function, are written with their module.
t038() = @top struct SlotParent <: Core.SlotNumber(1) end
t039() = @top struct FunctionParent <: sin end

# F53. A member bounded by Union{} keeps its place in the tuple.
function t040()
    ((Tuple{W,Real} where W<:Union{}) <: (Tuple{U,U} where U),
     (Tuple{W,Int} where W<:Union{}) <: (Tuple{U,U} where U),
     (Tuple{V,W} where {W<:Union{},V>:Number}) <: (Tuple{U,U} where U),
     (Tuple{W,X} where {W<:Union{},X<:Union{}}) <: (Tuple{U,U} where U))
end

# F53. V holds W because W is its lower bound.
function t041()
    ((Tuple{Vector{V},W} where {W,V>:W}) <: (Tuple{Vector{U},U} where U),
     (Tuple{Vector{V},W} where {W,V}) <: (Tuple{Vector{U},U} where U),
     (Tuple{Vector{W},V} where {W,V>:W}) <: (Tuple{Vector{U},U} where U))
end

# F46. A type's own parameters in another order.
function t042()
    @top begin
        mutable struct Swap{T,N}
            back::Swap{N,T}
            Swap{T,N}() where {T,N} = new()
        end
        fieldtype(Swap{Int,3}, 1) === Swap{3,Int}
    end
end

# F67. A static parameter that bounds another one, and one with a lower bound: which value it has, or none.
above_one(x::W, y::V) where {W<:Int, W<:V<:Union{Nothing,Int}} = (W, V)
t043() = above_one(1, 1)
between_two(x::U, y::U, z::Tuple{U}) where {Union{Nothing,Int}<:U<:Union{Nothing,Int}} = @isdefined(U)
t044() = (between_two(1, nothing, (1,)), between_two(1, 1, (1,)))
only_above(x::V) where {W>:Int, V>:W} = (@isdefined(W), @isdefined(V))
t045() = only_above(1)
its_upper(x::U, y::Vector{U}) where {V, U, Nothing<:W<:Int, X>:W} = (U, @isdefined(V), @isdefined(W))
t046() = its_upper(1, [2])
through_another(x::Vector{U}) where {W, W<:V<:Vector{W}, U>:Union{Nothing,V}} = (U, @isdefined(V))
t047() = through_another(Union{Nothing,Int}[1])
one_below(x::V) where {W<:Int, W<:V<:Real} = V
t048() = (one_below(1), one_below(1.5))
type_above(x::U) where {U>:Type{Int}} = U
t049() = type_above(Int)
nothing_below(x::V, y::V) where {Int<:W<:Real, W<:V<:Real} = @isdefined(V)
t050() = try nothing_below(1, 1.5) catch e; e isa MethodError end

# F68. A field whose type can't be made is Union{}.
struct Holder{N}
    x::NTuple{N,Int}
end
struct Small{T<:Real}
    a::T
end
struct Outer{T}
    r::Small{T}
    u::Union{Nothing,T}
    t::T
    w::Tuple{T,Int}
    v::Vector{Small{T}}
    m::Small{<:T}
end
its_fields(S) = (fieldtype(S, 1), fieldtype(S, 2), fieldtype(S, 3), fieldtype(S, 4), fieldtype(S, 5), fieldtype(S, 6))
t051() = (fieldtype(Holder{:x}, 1), fieldtype(Holder{-1}, 1), fieldtype(Holder{Int8(2)}, 1), fieldtype(Holder{2}, 1), fieldtype(Holder, 1))
t052() = its_fields(Outer{String})
t053() = its_fields(Outer{3})
t054() = (its_fields(Outer{Int}), its_fields(Outer))

# F68. Only apply_type itself asks whether something may be a parameter.
function t055()
    @top begin
        mutable struct TextInside{T}
            x::TextInside{"a"}
        end
        fieldtype(TextInside{Int}, 1).parameters[1]
    end
end
function t056()
    @top begin
        mutable struct TextDeeper{T,N}
            x::Vector{TextDeeper{"a",N}}
        end
        fieldtype(TextDeeper{Int,2}, 1).parameters[1].parameters[2]
    end
end
function t057()
    @top mutable struct TextOutside{T}
        x::Array{TextOutside,"a"}
    end
end
function t058()
    @top mutable struct TextInTuple{T}
        x::Tuple{TextInTuple,"a"}
    end
end

# F69. What a variable has to contain is joined with its lower bound, one after the other, and that join has to be one concrete type.
function t059()
    ((Tuple{W,W} where Int<:W<:Int) <: (Tuple{S,S} where S>:Int),
     (Tuple{V,Int} where {W>:Number,W<:V<:Int}) <: (Tuple{U,U} where U),
     (Tuple{Int,V} where {W>:Number,W<:V<:Int}) <: (Tuple{U,U} where U),
     (Tuple{T,T} where {W>:Any,W<:T<:Union{}}) <: (Tuple{U,U} where U>:Vector{Int}),
     (Tuple{Tuple{V},V} where {W>:Integer,W<:V<:Union{}}) <: (Tuple{Tuple{U},U} where U))
end
# F69. What a variable contained before it was pinned lay below its own bound.
function t060()
    ((Tuple{W,Type{V}} where {W>:Vector,W<:V<:Union{}}) <: (Tuple{U,Type{U}} where U<:Vector),
     (Tuple{Tuple{W},Vector{T}} where {W>:Number,W<:T<:Union{}}) <: (Tuple{Tuple{U},Vector{U}} where U<:Real),
     (Tuple{U,Vector{U}} where U>:Int) <: (Tuple{W,Vector{V}} where {W>:Any,V>:W}),
     (Tuple{Vector{U},Vector{U}} where U>:Union{Nothing,Int}) <: (Tuple{Vector{T},Vector{T}} where {W<:Number,W<:V<:Union{Nothing,Int},T>:V}))
end
