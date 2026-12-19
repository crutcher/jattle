f() do
end
f() do; end
f() do x
end
f() do x; end
f() do x
    x
end
f() do x; x end
f() do x, y
    x + y
end
f() do x, y; x + y end
f() do
    a
end
f() do; a end
f() do; a; b end
f(a) do x
    x
end
f(a, b) do x
    x
end
f(a; k = 1) do x
    x
end
f(a...) do x
    x
end
f() do (a, b)
    a
end
f() do (a, b), c
    a
end
f() do x::T
    x
end
f() do x::T, y::S
    x
end
f() do x...
    x
end
f() do x, y...
    x
end
f() do ; x = 1
    x
end
f() do x
    a
    b
end
a.f() do x
    x
end
a.b.f(c) do x
    x
end
A{T}() do x
    x
end
f()() do x
    x
end
y = f() do x
    x
end
y = f(a) do x; x end
f() do x
    g() do y
        x + y
    end
end
f(g() do x; x end)
f() do x
    x
end + 1
f() do x
    x
end.a
f() do x
    x
end[1]
f() do x
    x
end(y)
f() do _
end
f() do # comment
    a
end
f(a) do
    return 1
end
x |> f() do y
    y
end
return f() do x
    x
end
f() do x a end
