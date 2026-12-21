# A name both local and global in one scope is a syntax error from lowering, after what runs before.
println(1)
let
    local x
    global x
end
