struct A end
struct A; end
struct A
end
struct A x end
struct A x; y end
struct A
    x
end
struct A
    x
    y
end
struct A
    x::T
    y::S
end
struct A{T}
    x::T
end
struct A{T, S}
    x::T
    y::S
end
struct A{T <: S}
    x::T
end
struct A <: B
end
struct A{T} <: B{T}
    x::T
end
struct A{T <: Real, N} <: AbstractArray{T, N}
    data::Array{T, N}
end
struct A <: B.C end
struct A
    x::Int
    A(x) = new(x)
end
struct A{T}
    x::T
    A{T}(x) where T = new{T}(x)
    function A(x::T) where T
        new{T}(x)
    end
end
struct A
    x; y
    z
end
struct A
    "about x"
    x
    """
    about y
    """
    y
end
struct A
    x::Int = 1
end
struct A
    x # comment
end
struct A
    const x
end
struct A
    @m x
end
struct A
    x::Union{T, Nothing}
    y::Vector{T} where T
end
mutable struct A end
mutable struct A
end
mutable struct A
    x
end
mutable struct A
    x::T
    y::S
end
mutable struct A{T} <: B{T}
    x::T
end
mutable struct A
    const x::Int
    y::Int
end
mutable struct A
    const x
    const y::T = 1
end
mutable struct A
    @atomic x::Int
end
mutable struct A x; y end
mutable struct A
    x
    A() = new()
end
struct $A end
struct A.B end
struct A{T} where T end
struct struct_ end
x = struct A end
