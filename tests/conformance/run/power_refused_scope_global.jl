# As `power_refused_scope.jl`, declared global: this `x` is Main's, so the `let` prints 2, then 3 (#940).
x = 2
let
    if false
        global x ^= -1
    end
    println(x)
    x = 3
end
println(x)
