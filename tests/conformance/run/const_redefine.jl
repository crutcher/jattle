# `const` (#1867): a constant redefined to another value, or a value of another type, is silent, and a
# method reads the newest; the declaration's value is the statement's; a constant may take the name of a
# function, a type, or one of Base's, or of a global only declared, at the top or inside a block.
const a = 1
println(a)
const a = 2
println(a)
const a = 1.5
println(a)
x = (const b = 5)
println(x, b)
f(y) = y + 1
const f = 3
println(f)
abstract type A end
const A = "a"
println(A)
const sin = 4
println(sin)
global g
const g = 6
println(g)
if true
    const h = 7
end
println(h)
let
    global k
    const k = 8
end
println(k)
c() = a
println(c())
const a = 9
println(c())
