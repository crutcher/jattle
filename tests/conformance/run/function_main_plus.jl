# A `+` defined in Main shadows Base's, which Main hadn't used (#656).
+(x, y) = 42
println(1 + 2)
