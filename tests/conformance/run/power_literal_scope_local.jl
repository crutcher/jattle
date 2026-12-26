# As `power_literal_scope.jl`, the update declared local (#940).
x = 2
let
    if false
        local x ^= -1
    end
    println(x)
end
