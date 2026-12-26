# A foreign global: `cglobal` lowers to `foreignglobal` (#2083), and eval refuses it by its name, since
# no environment binds it yet (ADR 0010, #2475).
# Lifted by: #2479
println(1)
println(cglobal(:jl_options) isa Ptr)
