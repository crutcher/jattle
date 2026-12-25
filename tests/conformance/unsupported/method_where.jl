# A method with a static parameter, `where T` (#1235 desugars it; its IR and eval are #1236).
# Lifted by: #1236
println(1)
first_of(t::Tuple{T, T}) where T = t[1]
println(first_of((2, 3)))
