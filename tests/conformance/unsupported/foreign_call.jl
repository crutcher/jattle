# A foreign call: `ccall` lowers to `foreigncall` as JuliaLowering does (#2083), and eval refuses it by
# its entry's name, since no environment binds it yet (ADR 0010, #2475).
# Lifted by: #2479
println(1)
println(ccall(:uv_os_getpid, Int32, ()) > 0)
