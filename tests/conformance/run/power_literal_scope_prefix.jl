# As `power_literal_scope_base.jl`, the call written before its arguments (#940). In a block, as `(y = 3)` there
# is a keyword argument.
y = 2
let
    if false
        ^(begin y = 3 end, -1)
    end
    println(y)
end
