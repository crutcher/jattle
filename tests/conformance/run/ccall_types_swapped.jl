# `ccall`'s argument types not a tuple, with its return type one, as if the two were swapped: a syntax
# error from lowering (#2083), its hint rc1's.
println(1)
ccall(:jl_getpid, (Cint,), Cint, 1)
