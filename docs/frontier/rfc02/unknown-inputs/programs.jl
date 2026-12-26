# The functions that the theorems are about. The calls only make the exporter take every branch's methods along.
g(x) = x - 1
f(x) = x > 0 ? x + 1 : g(x)

function s(n)
    r = 0
    while n > 0
        r += n
        n -= 1
    end
    r
end

function sref(n)
    r = Ref(0)
    while n > 0
        r[] += n
        n -= 1
    end
    r[]
end

mutable struct Sum
    total::Int
end
function sfield(n)
    r = Sum(0)
    while n > 0
        r.total += n
        n -= 1
    end
    r.total
end

function add!(r::Sum, n)
    while n > 0
        r.total += n
        n -= 1
    end
    r.total
end

function total(v::Vector{Int})
    r = 0
    i = 1
    while i <= length(v)
        r += v[i]
        i += 1
    end
    r
end

# for the script alone (flatten.ts)
function gcds(a, b)
    while a != b
        if a > b
            a -= b
        else
            b -= a
        end
    end
    a
end

function power(b, e)
    r = 1
    while e > 0
        if e & 1 == 1
            r *= b
        end
        b *= b
        e >>= 1
    end
    r
end

function pairs(n)
    r = 0
    i = 0
    while i < n
        j = 0
        while j < i
            r += j
            j += 1
        end
        i += 1
    end
    r
end

# a caller of `s`
twice(n) = s(n) + s(n)

t001() = f(5)
t002() = f(-5)
t003() = s(3)
t004() = sref(3)
t005() = sfield(3)
t006() = add!(Sum(4), 3)
t007() = total([4, 5, 6])
t008() = gcds(12, 18)
t009() = power(3, 5)
t010() = pairs(4)
t011() = twice(4)

function fill_with!(v::Vector{Int}, x::Int)
    i = 1
    while i <= length(v)
        v[i] = x
        i += 1
    end
    v
end

function add_to!(v::Vector{Int}, w::Vector{Int})
    i = 1
    while i <= length(v)
        v[i] += w[i]
        i += 1
    end
    v
end

at_index(v::Vector{Int}, j::Int) = v[j]

t012() = fill_with!([4, 5], 7)[2]
t013() = add_to!([4, 5], [1, 3])[2]
t014() = (v = [4, 5]; add_to!(v, v)[1])
t015() = at_index([4, 5], 1)
t016() = at_index([4, 5], 3)
t017() = Base._fill!([4, 5], 7)[2]
