# Which types with a free variable have a layout, what the record says, and which types share one. rc1's rule has cases that a simpler one gets wrong:
# a field `Tuple{Real}` leaves a parametric struct without a layout, and `Vector{T}` doesn't; a union does if its members could become one.
w(t) = (p = getfield(t, :layout); p === C_NULL ? print("none") : (q = convert(Ptr{UInt32}, p); for i in 1:5; print(unsafe_load(q, i), " "); end))
s(t, u) = print(getfield(t, :layout) === getfield(u, :layout))
const V = TypeVar(:V)
struct Q{T}; x::Int; end
struct P1{T}; x::T; end
struct A2{T,S}; x::T; end
struct E0 end
struct E1{T} end
struct Sm{T}; x::Int8; end
struct Nx{T}; x::Q{T}; y::Int8; end
struct One; x::Int; end
mutable struct Mu{T}; x::T; end
mutable struct Mq{T}; x::Q{T}; y::Q{Vector{T}}; end
abstract type Ab{T} end
struct Sa{T} <: Ab{T}; x::Int; end
struct Sb{T} <: Ab{T}; x::Int; end
module Inner; struct Z; x::Int; end; module Deeper; struct Y; x::UInt; end; end; end
struct F1{T}; x::Tuple{Real}; end
struct F2{T}; x::Vector{T}; end
struct F3{T}; x::Tuple{T}; end
struct F4{T}; x::(NTuple{N,Int} where N); end
struct F5{T}; x::Union{Nothing,Q{T}}; end
struct F6{T}; x::Union{Nothing,T}; end
struct F7{T}; x::Type{T}; end
struct F8{T}; x::Union{Q{T},Q{Int}}; end
struct F9{T}; x::Union{Q{T},Val{T}}; end
struct F10{T}; x::(Q{S} where S<:T); end
struct F11{T}; x::Real; end
struct F12{T}; x::Union{Vector{T},Vector{Int}}; end
struct F13{T}; x::Union{Vector{T},Q{T}}; end
struct F14{T}; x::Type{Vector{T}}; end
struct F15{T}; x::Union{Int,Type{T}}; end
struct F16{T}; x::(P1{S} where S); end
struct F17{T}; x::Nx{T}; end
struct F18{T}; x::NamedTuple{(:a,),Tuple{Int}}; end
struct F19{T}; x::NamedTuple{(:a,),Tuple{Real}}; end
struct F20{T}; x::A2{Int,T}; end
struct F21{T}; x::Tuple{Vararg{Int}}; end
struct F22{T}; x::NamedTuple; end
struct F23{T}; x::Tuple{Int,Q{Int}}; end
struct F24{T}; x::Union{Sa{T},Sb{T}}; end
struct F25{T}; x::Union{Ab{T},Sb{T}}; end
struct F26{T}; x::Union{Ab{T},Int}; end
struct F27{T}; x::Union{Sm{T},Int32}; end
struct F28{T}; x::A2{T,Int}; end
struct F29{T}; x::Union{Type{Vector{T}},DataType}; end
struct F30{T}; x::Union{Type{Vector{T}},Int}; end
struct F31{T}; x::NamedTuple{(:a,),Tuple{T}}; end
struct F32{T}; x::Ptr{T}; end
struct F33{T}; x::Memory{T}; end
struct F34{T}; x::Union{Sm{T},(Vector{S} where S)}; end
struct F35{T}; x::Union{Sm{T},(Sm{S} where S)}; end
struct F36{T}; x::Union{Tuple{T},Int}; end
struct F37{T}; x::Ref{T}; end
struct F38{T}; x::Mu{T}; end
struct F39{T}; x::Val{T}; end
struct F40{T}; x::Union{Missing,Nx{T},E1{T}}; end
t001() = (w(F1{V}); print("; "); w(F1{Int}))
t002() = (w(F2{V}); print("; "); w(F2{Int}))
t003() = (w(F3{V}); print("; "); w(F3{Int}))
t004() = (w(F4{V}); print("; "); w(F4{Int}))
t005() = (w(F5{V}); print("; "); w(F5{Int}))
t006() = (w(F6{V}); print("; "); w(F6{Int}))
t007() = (w(F7{V}); print("; "); w(F7{Int}))
t008() = (w(F8{V}); print("; "); w(F8{Int}))
t009() = (w(F9{V}); print("; "); w(F9{Int}))
t010() = (w(F10{V}); print("; "); w(F10{Int}))
t011() = (w(F11{V}); print("; "); w(F11{Int}))
t012() = (w(F12{V}); print("; "); w(F12{Int}))
t013() = (w(F13{V}); print("; "); w(F13{Int}))
t014() = (w(F14{V}); print("; "); w(F14{Int}))
t015() = (w(F15{V}); print("; "); w(F15{Int}))
t016() = (w(F16{V}); print("; "); w(F16{Int}))
t017() = (w(F17{V}); print("; "); w(F17{Int}))
t018() = (w(F18{V}); print("; "); w(F18{Int}))
t019() = (w(F19{V}); print("; "); w(F19{Int}))
t020() = (w(F20{V}); print("; "); w(F20{Int}))
t021() = (w(F21{V}); print("; "); w(F21{Int}))
t022() = (w(F22{V}); print("; "); w(F22{Int}))
t023() = (w(F23{V}); print("; "); w(F23{Int}))
t024() = (w(F24{V}); print("; "); w(F24{Int}))
t025() = (w(F25{V}); print("; "); w(F25{Int}))
t026() = (w(F26{V}); print("; "); w(F26{Int}))
t027() = (w(F27{V}); print("; "); w(F27{Int}))
t028() = (w(F28{V}); print("; "); w(F28{Int}))
t029() = (w(F29{V}); print("; "); w(F29{Int}))
t030() = (w(F30{V}); print("; "); w(F30{Int}))
t031() = (w(F31{V}); print("; "); w(F31{Int}))
t032() = (w(F32{V}); print("; "); w(F32{Int}))
t033() = (w(F33{V}); print("; "); w(F33{Int}))
t034() = (w(F34{V}); print("; "); w(F34{Int}))
t035() = (w(F35{V}); print("; "); w(F35{Int}))
t036() = (w(F36{V}); print("; "); w(F36{Int}))
t037() = (w(F37{V}); print("; "); w(F37{Int}))
t038() = (w(F38{V}); print("; "); w(F38{Int}))
t039() = (w(F39{V}); print("; "); w(F39{Int}))
t040() = (w(F40{V}); print("; "); w(F40{Int}))
t041() = w(P1{V})
t042() = w(A2{Int,V})
t043() = w(A2{V,Int})
t044() = w(E1{V})
t045() = w(Mu{V})
t046() = w(Mq{V})
t047() = w(Mq{Int})
t048() = w(Memory{V})
t049() = w(MemoryRef{V})
t050() = w(Ptr{V})
t051() = w(Base.RefValue{V})
t052() = w(Pair{Int,V})
t053() = w(Set{V})
t054() = w(Memory{3})
t055() = w(Memory{One})
t056() = w(Tuple)
t057() = w(Tuple{V})
t058() = w(Tuple{Vararg{Int}})
t059() = w(Tuple{Int,Real})
t060() = w(NamedTuple{(:a,),Tuple{Real}})
t061() = w(NamedTuple{(:a,),Tuple{V}})
t062() = w(AbstractArray{Int,V})
t063() = w(Ab{Int})
t064() = w(Any)
t065() = w(String)
t066() = w(Module)
t067() = s(P1{Int}, One)
t068() = s(Q{V}, One)
t069() = s(Q{V}, Q{Int})
t070() = s(P1{Int}, Some{P1{Int}})
t071() = s(P1{Int}, Some{Int})
t072() = s(E0, E1{V})
t073() = s(E0, Nothing)
t074() = s(Nothing, Missing)
t075() = s(Val{V}, Val{One})
t076() = s(MemoryRef{V}, MemoryRef{Int})
t077() = s(MemoryRef{V}, MemoryRef{One})
t078() = s(Memory{One}, Memory{P1{UInt}})
t079() = s(Memory{One}, Memory{Int})
t080() = s(Inner.Z, Inner.Deeper.Y)
t081() = s(Vector{One}, Vector{Any})
t082() = s(Vector{One}, Vector{E0})
t083() = s(Tuple{One}, One)
t084() = s(Tuple{One}, Tuple{Int})
t085() = s(Ptr{One}, Ptr{V})
t086() = s(Nx{V}, Nx{Int})
t087() = s(F6{V}, F6{Int})
t088() = s(Mu{One}, P1{One})
t089() = s(Mu{Any}, P1{Any})
t090() = s(typeof(w), E0)
t091() = s(typeof(w), typeof(sin))
