# An assignment in a refused power's base makes `y` the `let`'s own (#940).
y = 2
let
    if false
        (y = 3)^-1
    end
    println(y)
end
