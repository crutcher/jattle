x = CartesianIndices((1:0,))
a = Base.get_world_counter(); b = Base.get_world_counter()
for w in (a,b); println(typeof(Base.invoke_in_world(w, zero, x))); end
