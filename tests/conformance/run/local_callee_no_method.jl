# A function in a local, called with no method for its arguments (#745): Julia names the function.
f(x::Int) = x + 1
function g(h)
    println(h(1))
    h(true)
end
g(f)
