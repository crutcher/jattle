# The only handle is in a waiting caller's slot: the statement that made `b`'s object has since made another.
mutable struct M
    x
end
callee() = (M(0); M(1); 3)
function caller()
    a = M(40)
    b = a
    i = 1
    while i < 4
        b = a
        a = M(40 + i)
        i = i + 1
    end
    n = callee()
    b.x + n
end
println(caller())
