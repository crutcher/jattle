# As `power_refused_scope_base.jl`, the exponent in parentheses (#940).
y = 2
let
    if false
        (y = 3)^(-1)
    end
    println(y)
end
