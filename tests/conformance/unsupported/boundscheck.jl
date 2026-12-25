# `@boundscheck` (#2077): whether its block runs depends on inlining. Julia 1.14 at `-O1` skips it when
# the function is inlined into a caller's `@inbounds`, and runs it otherwise, so Verne refuses it.
# Lifted by: #2077
println(1)
@inline function g(x)
    @boundscheck println("checked")
    x
end
f() = @inbounds g(1)
println(f())
