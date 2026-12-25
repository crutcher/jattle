# A `^` of Main's own: Julia calls it, through `Base.literal_pow`'s fallback, and prints 7. Refused with the
# rest (#940), as desugaring can't tell whose `^` it is.
# Lifted by: #940
^(a, b) = 7
println(2^-1)
