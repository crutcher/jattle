# `^` of `Int64`s and `Bool`s (#940), by literals and by values: it wraps mod 2^64, as `*` does.
println(2^3)
println(2^63)
println(2^64)
println(3^40)
println(0^0)
println(-3^2)
println((-3)^3)
println(2^3^2)
x = 7
p = 0
while p < 4
    println(x^p)
    global p += 1
end
# A negative power of 1 or -1 has a value: `n` isn't a literal, which would be another function's.
n = -3
println(1^n)
println((-1)^n)
println((-1)^(n - 1))
# A `Bool`'s power is a `Bool`, and a power by a `Bool` its base's.
println(true^n)
println(true^0, false^0, false^5)
println(5^true, 5^false, 0^false)
println(true^true, true^false, false^true, false^false)
# The update, a power of a tuple's element, and `^` as a value.
y = 3
y ^= 4
println(y)
t = (2, 5)
println(t[1]^t[2])
f = ^
println(f(2, 5))
println(^)
println(^(3, 3))
