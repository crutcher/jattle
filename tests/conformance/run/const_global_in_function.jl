# `global const` in a function (#2373) is 1.14's error for any `const` there, after what runs before.
println(1)
function g()
    global const z = 1
    z
end
println(g())
