# A refused power still assigns, for scopes (#940): `x` is the `let`'s own, so reading it throws, though the
# power never runs. Main's `x` is 2.
x = 2
let
    if false
        x ^= -1
    end
    println(x)
end
