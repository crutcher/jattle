# `isa`, `typeof` and `===` of tuples that hold types (#1004).
println((Bool, 2) isa Tuple{Type{Bool}, Int}, (Bool, 2) isa Tuple{DataType, Int}, (Bool, 2) isa Tuple{Type, Int})
println(Bool isa Type{Bool}, Bool isa DataType, (Bool,) isa Tuple{Type{Bool}}, ((Bool,),) isa Tuple{Tuple{DataType}})
println(typeof((Int, 1)), typeof(((Union{Int, Bool},), Union{}, Type{Int})))
println(typeof((Int, 1)) === Tuple{DataType, Int}, typeof((Int, 1)) === typeof((Bool, 1)))
println(convert(Tuple{DataType, Int}, (Int, 1)))
