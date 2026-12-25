# The world in an exception is the one at the throw, not at the read.
f(x::Int) = x
try
    f(true)
catch
    a = current_exceptions()[end].exception
    global h(x) = x
    b = current_exceptions()[end].exception
    println(a === b, " ", a.world == b.world, " ", a.world < Base.get_world_counter())
end
