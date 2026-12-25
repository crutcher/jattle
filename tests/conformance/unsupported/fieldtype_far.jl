# Julia cuts a position to 32 bits past a `Vararg` and in a union, so this is `Any` (#836).
# Lifted by: #836
println(fieldtype(Tuple, 4294967297))
