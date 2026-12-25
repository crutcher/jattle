# An index of another width than `Int64`s (#2057). It was a `MethodError`.
# Lifted by: #2144
t = (1, 2)
println(t[0x02])
