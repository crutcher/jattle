x = CartesianIndices((1:2,))
a = Base.get_world_counter()
Base.include_string(Base, "negate(x) = -x", "int.jl")
b = Base.get_world_counter()
for w in (a, b, a, b)
    try
        println(w," ",typeof(Base.invoke_in_world(w, zero, x)))
    catch e
        println(w," ",typeof(e))
    end
end
