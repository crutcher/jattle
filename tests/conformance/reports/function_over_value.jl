# A function defined over a name that holds a value is an error (#656).
f = 1
println(f)
function f(x)
    x
end
