# `@ccall`'s callee must be a name, `lib.f` or `$p`: a string is a syntax error from lowering (#2083).
println(1)
@ccall "getpid"()::Cint
