x -> y
x -> x + 1
x -> x, y
x -> (x, y)
(x) -> x
(x, y) -> x + y
() -> 1
x -> y -> z
(x -> y) -> z
x::T -> x
(x::T) -> x
(x::T, y::S) -> x
(x, y...) -> y
(x...) -> x
(x = 1) -> x
(x, y = 1) -> x
(x; y) -> y
(x; y = 1) -> y
(; a) -> a
((a, b),) -> a
((a, b), c) -> a
_ -> 1
x -> begin
    x
end
x -> (y; z)
x -> y = z
x -> y ? a : b
x -> if x a else b end
a = x -> y
a = (x, y) -> x * y
f(x -> x)
f(x -> x, y)
f(a, x -> x)
map(x -> 2x, xs)
map((x, y) -> x + y, xs, ys)
x -> x -> x -> x
(x -> x)(1)
x ->
    y
function (x)
    x
end
function (x, y)
    x + y
end
function ()
end
function (x) x end
function (x::T; k = 1) where T
    x
end
