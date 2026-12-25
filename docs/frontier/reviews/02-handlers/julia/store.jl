global z::Int = 1
q() = "s"
try; global z = q(); catch; println(1); end
