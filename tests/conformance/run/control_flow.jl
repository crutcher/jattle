# `if`, `elseif`, `else` and `?:`, with `&&` and `||` in their conditions.
x = 7
if x < 5
    println(1)
elseif x < 10 && x != 8
    println(2)
else
    println(3)
end
println(x > 5 ? x * 2 : x)
y = (x == 7 || x == 8) ? 100 : 200
println(y)
# `while` with `break` and `continue`.
k = 0
while true
    global k += 1
    k == 2 && continue
    k > 5 && break
    println(k)
end
println(k)
