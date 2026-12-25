# Which types have a layout, and which share one. On 2026-12-25 the definition differed from rc1 in 10 of these 20 (register, F38).
struct Q{T}; x::Int; end
struct P1{T}; x::T; end
struct Pt; x::Int; y::Int; end
abstract type Ab end
t001() = print(getfield(Vector{TypeVar(:T)}, :layout) === C_NULL)
t002() = print(getfield(P1{TypeVar(:T)}, :layout) === C_NULL)
t003() = print(getfield(Q{TypeVar(:T)}, :layout) === C_NULL)
t004() = print(getfield(Q{TypeVar(:T)}, :layout) === getfield(Q{TypeVar(:T)}, :layout))
t005() = print(getfield(Val{TypeVar(:T)}, :layout) === getfield(Val{TypeVar(:T)}, :layout))
t006() = print(getfield(Vector{Int}, :layout) === C_NULL)
t007() = print(getfield(Q{Int}, :layout) === getfield(Q{Int}, :layout))
t008() = print(getfield(Vector{TypeVar(:T)}, :layout) === getfield(Vector{TypeVar(:T)}, :layout))
t009() = print(getfield(Real, :layout) === C_NULL)
t010() = print(getfield(Q{Int}, :layout) === getfield(Q{Float64}, :layout))
t011() = print(getfield(Ab, :layout) === C_NULL)
t012() = print(getfield(Pt, :layout) === C_NULL)
t013() = print(getfield(P1{Int}, :layout) === getfield(P1{UInt}, :layout))
t014() = print(getfield(P1{Int}, :layout) === getfield(P1{Int32}, :layout))
t015() = print(getfield(Memory{Int}, :layout) === getfield(Memory{UInt}, :layout))
t016() = print(getfield(Tuple{Int}, :layout) === C_NULL)
t017() = print(getfield(Tuple{Real}, :layout) === C_NULL)
t018() = print(getfield(Ptr{TypeVar(:T)}, :layout) === getfield(Ptr{Int}, :layout))
t019() = print(getfield(Int, :layout) === getfield(UInt, :layout))
t020() = print(getfield(Array, :body) === getfield(Array, :body))
