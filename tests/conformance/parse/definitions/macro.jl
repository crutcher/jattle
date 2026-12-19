macro m end
macro m() end
macro m(x) end
macro m(x) x end
macro m()
end
macro m(x)
    x
end
macro m(x, y)
    esc(x)
end
macro m(x...)
end
macro m(x, y...)
end
macro m(x::T)
end
macro m(x = 1)
end
macro m(x; k = 1)
end
macro m(x)
    quote
        $x
    end
end
macro m(x)
    :($x + 1)
end
macro m_str(s)
    s
end
macro m_cmd(s)
    s
end
macro A.m(x)
end
macro +(x)
end
macro $m(x)
end
macro m(x)::T
end
macro m(x) where T
end
macro m(x) return x end
macro var"m!"(x)
end
