# A `^` of Main's own: Julia calls it, through `Base.literal_pow`'s fallback, and prints 7. Verne's
# `literal_pow` refuses a `^` that isn't Base's until its fallback is a prelude method (#2358).
# Lifted by: #2358
^(a, b) = 7
println(2^-1)
