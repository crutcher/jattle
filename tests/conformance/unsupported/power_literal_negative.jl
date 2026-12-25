# A literal negative power is `Base.literal_pow`'s in Julia, 0.5 here, where `2^n` throws (#940).
# Lifted by: #940
println(2^3)
println(2^-1)
