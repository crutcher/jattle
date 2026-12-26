x = Base.Generator(zero, CartesianIndices((1:0,)))
a = Base.get_world_counter(); b = Base.get_world_counter()
for w in (a,b); println(Base.invoke_in_world(w, Base._return_type, Base._iterator_upper_bound, Tuple{typeof(x)})); end
