# `@ccall` with no return type annotation is a syntax error from lowering, JuliaLowering's
# `ccall_macro_parse`'s (#2083), after what runs before.
println(1)
@ccall getpid()
