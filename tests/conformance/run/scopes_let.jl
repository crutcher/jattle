# `let` makes new locals; `local` and `global` in blocks.
x = 1
let x = 10
    println(x)
end
println(x)
let
    local y = 5
    global z = y + 1
end
println(z)
three = 3
begin
    w = 4
end
println(w + three)
