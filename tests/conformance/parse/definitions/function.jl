function f end
function f() end
function f(x) end
function f(x) x end
function f(x); end
function f(x); x; end
function f()
end
function f(x)
    x
end
function f(x, y)
    x + y
end
function f(x, y)
    a = x
    b = y
    return a + b
end
function f(x::T)
end
function f(x::T, y::S)
end
function f(::T)
end
function f(::T, ::S)
end
function f(x = 1)
end
function f(x, y = 1)
end
function f(x::T = 1)
end
function f(x = 1, y = x)
end
function f(x...)
end
function f(x, y...)
end
function f(x::T...)
end
function f(::T...)
end
function f(; a)
end
function f(; a = 1)
end
function f(; a, b = 1)
end
function f(; a::T = 1)
end
function f(; a...)
end
function f(x; a)
end
function f(x, y = 1; a, b = 2, c...)
end
function f(x;)
end
function f(x)::T
end
function f(x::S)::T
    x
end
function f(x)::Union{T, S}
end
function f(x::T) where T
end
function f(x::T) where {T}
end
function f(x::T) where T <: S
end
function f(x::T, y::S) where {T, S}
end
function f(x::T, y::S) where {T, S <: Real}
end
function f(x::T) where T where S
end
function f(x::T)::T where T
end
function f(x::T)::T where {T <: Real}
    x
end
function f(x::Vector{T}) where T
end
function (f::F)(x)
end
function (::F)(x)
end
function (f::F{T})(x) where T
end
function A.f(x)
end
function A.B.f(x)
end
function +(a, b)
end
function Base.:+(a, b)
end
function Base.:(==)(a, b)
end
function ==(a, b)
end
function !(a)
end
function f{T}(x::T)
end
function A{T}(x) where T
end
function f((a, b))
end
function f((a, b), c)
end
function f(@nospecialize(x))
end
function f(@nospecialize x)
end
function $f(x)
end
function f($x)
end
function f(x) return x end
function f(x)
    function g(y)
        x + y
    end
    g
end
function f(x,
           y)
end
function f(
    x,
    y;
    z,
)
end
function f(x) # comment
end
function f(x)

    x

end
function f(a.b)
end
function f(x::T = 1; y::S = 2) where {T, S}
    x
end
