# A `^` of Main's own: Julia calls it, through `Base.literal_pow`'s fallback, and prints 7. Verne's
# `literal_pow` refuses a `^` that isn't Base's, for now (#940).
# Lifted by: #940
^(a, b) = 7
println(2^-1)
