# Main's `Base` is a constant (#1608, #2352): assigning it in a function's global scope is 1.14's error,
# and nothing printed after.
function f()
    global Base = 2
end
f()
println(3)
