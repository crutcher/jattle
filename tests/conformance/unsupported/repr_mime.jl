# `repr(mime, x)` isn't supported (#744 left it; #1853).
# Lifted by: #1853
println(1)
println(repr("text/plain", 1))
