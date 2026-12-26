# `global x ^= -1`, in one declaration (#940): Main's `x` becomes 0.5.
x = 2
let
    global x ^= -1
end
println(x)
