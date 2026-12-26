# `x::Int` alone in a body is a type assertion in 1.14, not a declaration (#2080): reading `x`, which no
# assignment has reached, is `UndefVarError`.
function h()
    x::Int
    x = 2.5
end
h()
