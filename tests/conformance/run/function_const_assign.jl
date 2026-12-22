# A function is a constant: assigning its name is an error (#656).
function f(x)
    x
end
println(f(2))
f = 1
