# A position below 1 (#836), into a type whose fields go on for ever.
println(fieldtype(Tuple, 1))
fieldtype(Tuple, -1)
