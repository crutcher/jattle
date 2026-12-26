# A `ccall` with too few arguments is a syntax error from lowering, `expand_ccall`'s (#2083), after what
# runs before.
println(1)
ccall(:jl_getpid, Cint)
