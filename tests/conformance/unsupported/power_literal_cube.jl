# A literal power below -2 of an integer is `Float64(x)^p` in Julia, 0.125 here (#940): a power of a float,
# not yet run (#793).
# Lifted by: #793
println(2^-3)
